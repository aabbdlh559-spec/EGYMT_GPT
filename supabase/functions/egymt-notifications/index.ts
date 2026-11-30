import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { importPKCS8, jwtVerify, createRemoteJWKSet, SignJWT } from "npm:jose@5.10.0";

const FIREBASE_PROJECT_ID = "egymt-5d3ac";
const FIREBASE_KEYS = createRemoteJWKSet(
  new URL("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"),
);
const FIRESTORE_ROOT =
  `https://firestore.googleapis.com/v1/projects/${FIREBASE_PROJECT_ID}/databases/(default)/documents`;
const GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";
const FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging https://www.googleapis.com/auth/datastore";
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

function reply(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: corsHeaders });
}

async function verifyCaller(req: Request): Promise<string> {
  const header = req.headers.get("authorization") ?? "";
  const token = header.startsWith("Bearer ") ? header.slice(7) : "";
  if (!token) throw new Error("AUTH_REQUIRED");
  let payload;
  try {
    ({ payload } = await jwtVerify(token, FIREBASE_KEYS, {
      issuer: `https://securetoken.google.com/${FIREBASE_PROJECT_ID}`,
      audience: FIREBASE_PROJECT_ID,
      algorithms: ["RS256"],
    }));
  } catch (_) {
    throw new Error("AUTH_INVALID");
  }
  if (typeof payload.sub !== "string" || !payload.sub) throw new Error("AUTH_INVALID");
  return payload.sub;
}

type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
};

let cachedAccessToken: { token: string; expiresAt: number } | null = null;

async function getGoogleAccessToken(): Promise<string> {
  if (cachedAccessToken && cachedAccessToken.expiresAt > Date.now() + 60_000) {
    return cachedAccessToken.token;
  }
  const raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");
  if (!raw) throw new Error("FIREBASE_SERVICE_ACCOUNT_JSON_MISSING");
  const account = JSON.parse(raw) as ServiceAccount;
  if (
    account.project_id !== FIREBASE_PROJECT_ID ||
    !account.client_email ||
    !account.private_key
  ) {
    throw new Error("FIREBASE_SERVICE_ACCOUNT_INVALID");
  }

  const key = await importPKCS8(account.private_key, "RS256");
  const assertion = await new SignJWT({ scope: FCM_SCOPE })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(account.client_email)
    .setAudience(GOOGLE_TOKEN_URL)
    .setIssuedAt()
    .setExpirationTime("1h")
    .sign(key);

  const response = await fetch(GOOGLE_TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  const data = await response.json();
  if (!response.ok || typeof data.access_token !== "string") {
    console.error("Google OAuth token exchange failed", data);
    throw new Error("GOOGLE_AUTH_FAILED");
  }
  cachedAccessToken = {
    token: data.access_token,
    expiresAt: Date.now() + Number(data.expires_in ?? 3600) * 1000,
  };
  return data.access_token;
}

function fieldString(doc: any, key: string): string {
  const value = doc?.fields?.[key]?.stringValue;
  return typeof value === "string" ? value : "";
}

function fieldBool(doc: any, key: string): boolean {
  return doc?.fields?.[key]?.booleanValue === true;
}

function fieldStrings(doc: any, key: string): string[] {
  const values = doc?.fields?.[key]?.arrayValue?.values ?? [];
  return values
    .map((item: any) => item?.stringValue)
    .filter((value: unknown): value is string => typeof value === "string");
}

async function firestoreRequest(path: string, accessToken: string, init?: RequestInit) {
  const response = await fetch(`${FIRESTORE_ROOT}/${path}`, {
    ...init,
    headers: {
      Authorization: `Bearer ${accessToken}`,
      ...(init?.headers ?? {}),
    },
  });
  return response;
}

async function getDocument(path: string, accessToken: string): Promise<any | null> {
  const response = await firestoreRequest(path, accessToken);
  if (response.status === 404) return null;
  if (!response.ok) {
    console.error("Firestore document read failed", path, response.status, await response.text());
    throw new Error("FIRESTORE_READ_FAILED");
  }
  return await response.json();
}

async function listDocuments(path: string, accessToken: string): Promise<any[]> {
  const docs: any[] = [];
  let pageToken = "";
  do {
    const query = new URLSearchParams({ pageSize: "1000" });
    if (pageToken) query.set("pageToken", pageToken);
    const response = await firestoreRequest(`${path}?${query.toString()}`, accessToken);
    if (!response.ok) {
      console.error("Firestore collection read failed", path, response.status, await response.text());
      throw new Error("FIRESTORE_READ_FAILED");
    }
    const result = await response.json();
    docs.push(...(Array.isArray(result.documents) ? result.documents : []));
    pageToken = typeof result.nextPageToken === "string" ? result.nextPageToken : "";
  } while (pageToken && docs.length < 5000);
  return docs;
}

async function createDispatchOnce(id: string, uid: string, accessToken: string): Promise<boolean> {
  const response = await firestoreRequest(
    `notificationDispatches?documentId=${encodeURIComponent(id)}`,
    accessToken,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        fields: {
          actorUid: { stringValue: uid },
          createdAt: { timestampValue: new Date().toISOString() },
        },
      }),
    },
  );
  if (response.status === 409) return false;
  if (!response.ok) {
    console.error("Notification dispatch lock failed", response.status, await response.text());
    throw new Error("DISPATCH_LOCK_FAILED");
  }
  return true;
}

async function deleteInvalidToken(uid: string, tokenId: string, accessToken: string) {
  const path = `users/${encodeURIComponent(uid)}/deviceTokens/${encodeURIComponent(tokenId)}`;
  await firestoreRequest(path, accessToken, { method: "DELETE" });
}

async function sendToToken(
  token: string,
  title: string,
  body: string,
  data: Record<string, string>,
  accessToken: string,
  ownerUid: string,
  tokenId: string,
): Promise<boolean> {
  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${FIREBASE_PROJECT_ID}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: {
          token,
          notification: { title, body },
          data,
          android: {
            priority: "HIGH",
            notification: { channel_id: "egymt_messages" },
          },
        },
      }),
    },
  );
  if (response.ok) return true;
  const result = await response.json().catch(() => ({}));
  const errorStatus = result?.error?.status;
  const details = result?.error?.details ?? [];
  const unregistered = errorStatus === "NOT_FOUND" ||
    details.some((item: any) => item?.errorCode === "UNREGISTERED");
  if (unregistered) {
    await deleteInvalidToken(ownerUid, tokenId, accessToken);
    return false;
  }
  console.error("FCM send failed", response.status, result);
  return false;
}

async function sha256Hex(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

function messagePreview(message: any): string {
  const type = fieldString(message, "type").toUpperCase();
  if (type === "IMAGE") return "أرسل صورة";
  if (type === "AUDIO") return "أرسل رسالة صوتية";
  const content = fieldString(message, "content").trim();
  if (!content) return "رسالة جديدة";
  return content.length > 140 ? `${content.slice(0, 137)}...` : content;
}

async function processMessage(uid: string, body: any) {
  const channelType = body?.channelType;
  const channelId = body?.channelId;
  const messageId = body?.messageId;
  if (
    !["direct", "group"].includes(channelType) ||
    typeof channelId !== "string" ||
    !/^[a-zA-Z0-9_-]{1,150}$/.test(channelId) ||
    typeof messageId !== "string" ||
    !/^[a-zA-Z0-9_-]{1,150}$/.test(messageId)
  ) {
    return reply({ error: "REQUEST_INVALID" }, 400);
  }

  const accessToken = await getGoogleAccessToken();
  const isDirect = channelType === "direct";
  const parentPath = isDirect
    ? `directChats/${encodeURIComponent(channelId)}`
    : `groupChatChannel/${encodeURIComponent(channelId)}`;
  const messagePath = `${parentPath}/messages/${encodeURIComponent(messageId)}`;
  const [parent, message] = await Promise.all([
    getDocument(parentPath, accessToken),
    getDocument(messagePath, accessToken),
  ]);
  if (!parent || !message) return reply({ error: "MESSAGE_NOT_FOUND" }, 404);
  if (fieldString(message, "senderId") !== uid) {
    return reply({ error: "SENDER_MISMATCH" }, 403);
  }

  let recipientUids: string[] = [];
  let title = fieldString(message, "senderName") || "EGYMT";
  let notificationBody = messagePreview(message);

  if (isDirect) {
    const members = fieldStrings(parent, "members");
    if (members.length !== 2 || !members.includes(uid)) {
      return reply({ error: "CHAT_ACCESS_DENIED" }, 403);
    }
    recipientUids = members.filter((member) => member !== uid);
    for (const recipientUid of recipientUids) {
      const [senderBlock, recipientBlock] = await Promise.all([
        getDocument(`users/${encodeURIComponent(uid)}/blocked/${encodeURIComponent(recipientUid)}`, accessToken),
        getDocument(`users/${encodeURIComponent(recipientUid)}/blocked/${encodeURIComponent(uid)}`, accessToken),
      ]);
      if (senderBlock || recipientBlock) return reply({ error: "CHAT_BLOCKED" }, 403);
    }
  } else {
    const [callerMember, group] = await Promise.all([
      getDocument(`groupChatChannel/${encodeURIComponent(channelId)}/members/${encodeURIComponent(uid)}`, accessToken),
      getDocument(`groups/${encodeURIComponent(channelId)}`, accessToken),
    ]);
    if (!callerMember || !group) return reply({ error: "GROUP_ACCESS_DENIED" }, 403);
    if (fieldBool(group, "disabled")) return reply({ error: "GROUP_DISABLED" }, 403);
    const memberDocs = await listDocuments(
      `groupChatChannel/${encodeURIComponent(channelId)}/members`,
      accessToken,
    );
    recipientUids = memberDocs
      .map((doc) => doc.name?.split("/").pop())
      .filter((member: unknown): member is string => typeof member === "string" && member !== uid);
    const groupName = fieldString(group, "groupName");
    title = groupName || "EGYMT";
    notificationBody = `${fieldString(message, "senderName") || "عضو"}: ${notificationBody}`;
  }

  const tokenLists = await Promise.all(
    recipientUids.map(async (recipientUid) => ({
      uid: recipientUid,
      docs: await listDocuments(`users/${encodeURIComponent(recipientUid)}/deviceTokens`, accessToken),
    })),
  );

  const dispatchId = await sha256Hex(`${channelType}:${channelId}:${messageId}`);
  const firstDispatch = await createDispatchOnce(dispatchId, uid, accessToken);
  if (!firstDispatch) return reply({ sent: 0, duplicate: true });
  const targets: { uid: string; id: string; token: string }[] = [];
  for (const list of tokenLists) {
    for (const doc of list.docs) {
      const token = fieldString(doc, "token");
      const id = doc.name?.split("/").pop();
      if (token && typeof id === "string") targets.push({ uid: list.uid, id, token });
    }
  }

  const results = await Promise.all(
    targets.slice(0, 500).map((target) =>
      sendToToken(
        target.token,
        title,
        notificationBody,
        { channelType, channelId, messageId },
        accessToken,
        target.uid,
        target.id,
      )
    ),
  );
  const sent = results.filter(Boolean).length;
  return reply({ sent, recipients: recipientUids.length, devices: targets.length });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ error: "METHOD_NOT_ALLOWED" }, 405);
  try {
    const uid = await verifyCaller(req);
    const body = await req.json().catch(() => ({}));
    return await processMessage(uid, body);
  } catch (error) {
    const message = error instanceof Error ? error.message : "UNKNOWN_ERROR";
    if (message === "AUTH_REQUIRED" || message === "AUTH_INVALID") {
      return reply({ error: message }, 401);
    }
    if (message === "FIREBASE_SERVICE_ACCOUNT_JSON_MISSING") {
      return reply({ error: "SERVER_CONFIG_MISSING" }, 503);
    }
    console.error("EGYMT notification function failed", message);
    return reply({ error: "NOTIFICATION_SEND_FAILED" }, 500);
  }
});
