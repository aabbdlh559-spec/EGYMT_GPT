import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.49.1";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5.10.0";

const FIREBASE_PROJECT_ID = "egymt-5d3ac";
const BUCKET = "egymt-media";
const MAX_BYTES = 50 * 1024 * 1024;
const firebaseKeys = createRemoteJWKSet(new URL("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"));
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};
function response(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: cors });
}
async function verifyFirebaseToken(req: Request) {
  const auth = req.headers.get("authorization") ?? "";
  const token = auth.startsWith("Bearer ") ? auth.slice(7) : "";
  if (!token) throw new Error("AUTH_REQUIRED");
  const { payload } = await jwtVerify(token, firebaseKeys, {
    issuer: `https://securetoken.google.com/${FIREBASE_PROJECT_ID}`,
    audience: FIREBASE_PROJECT_ID,
    algorithms: ["RS256"],
  });
  if (typeof payload.sub !== "string" || !payload.sub) throw new Error("AUTH_INVALID");
  return { uid: payload.sub, token };
}
async function firestoreGet(path: string, token: string) {
  return await fetch(`https://firestore.googleapis.com/v1/projects/${FIREBASE_PROJECT_ID}/databases/%28default%29/documents/${path}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
}
async function assertNotBlockedByCaller(channelId: string, channelType: string, uid: string, token: string) {
  if (channelType !== "direct") return;
  const chatRes = await firestoreGet(`directChats/${encodeURIComponent(channelId)}`, token);
  if (!chatRes.ok) throw new Error(chatRes.status === 404 || chatRes.status === 403 ? "NOT_MEMBER" : "MEMBERSHIP_CHECK_FAILED");
  const chat = await chatRes.json();
  const members = chat?.fields?.members?.arrayValue?.values ?? [];
  const other = members.find((v: { stringValue?: string }) => v?.stringValue !== uid)?.stringValue;
  if (typeof other !== "string" || !other) throw new Error("CHANNEL_INVALID");
  const blockRes = await firestoreGet(`users/${encodeURIComponent(uid)}/blocked/${encodeURIComponent(other)}`, token);
  if (blockRes.ok) throw new Error("USER_BLOCKED");
  if (blockRes.status !== 404) throw new Error("BLOCK_CHECK_FAILED");
}
async function assertChannelMember(channelId: string, channelType: string, uid: string, token: string) {
  if (!/^[a-zA-Z0-9_-]{1,150}$/.test(channelId)) throw new Error("CHANNEL_INVALID");
  if (channelType === "group") {
    const res = await firestoreGet(`groupChatChannel/${encodeURIComponent(channelId)}/members/${encodeURIComponent(uid)}`, token);
    if (!res.ok) throw new Error(res.status === 404 || res.status === 403 ? "NOT_MEMBER" : "MEMBERSHIP_CHECK_FAILED");
    return;
  }
  if (channelType === "direct") {
    const res = await firestoreGet(`directChats/${encodeURIComponent(channelId)}`, token);
    if (!res.ok) throw new Error(res.status === 404 || res.status === 403 ? "NOT_MEMBER" : "MEMBERSHIP_CHECK_FAILED");
    const doc = await res.json();
    const members = doc?.fields?.members?.arrayValue?.values ?? [];
    if (!members.some((v: { stringValue?: string }) => v?.stringValue === uid)) throw new Error("NOT_MEMBER");
    return;
  }
  throw new Error("CHANNEL_TYPE_INVALID");
}
function getSupabaseAdmin() {
  const url = Deno.env.get("SUPABASE_URL");
  const secret =
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
    Deno.env.get("SUPABASE_SECRET_KEY");
  if (!url) throw new Error("SERVER_CONFIG_MISSING");
  if (typeof secret !== "string" || !secret) throw new Error("SERVER_SECRET_MISSING");
  return createClient(url, secret, { auth: { persistSession: false, autoRefreshToken: false } });
}
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return response({ error: "METHOD_NOT_ALLOWED" }, 405);
  try {
    const { uid, token } = await verifyFirebaseToken(req);
    const body = await req.json().catch(() => ({}));
    const action = typeof body?.action === "string" ? body.action : "";
    const channelId = typeof body?.channelId === "string" ? body.channelId : "";
    const channelType = typeof body?.channelType === "string" ? body.channelType : "";
    if (!channelId) return response({ error: "CHANNEL_REQUIRED" }, 400);
    await assertChannelMember(channelId, channelType, uid, token);
    const admin = getSupabaseAdmin();

    if (action === "deleteUpload") {
      const path = typeof body?.path === "string" ? body.path : "";
      const allowedPrefix = `groups/${channelId}/${uid}/`;
      if (!path.startsWith(allowedPrefix) || path.includes("..") || path.includes("//")) {
        return response({ error: "PATH_FORBIDDEN" }, 403);
      }
      const { error } = await admin.storage.from(BUCKET).remove([path]);
      if (error) {
        console.error("Media cleanup error", error.message);
        return response({ error: "MEDIA_CLEANUP_FAILED" }, 500);
      }
      return response({ deleted: true });
    }

    if (action === "signedUrl") {
      const path = typeof body?.path === "string" ? body.path : "";
      if (!path.startsWith(`groups/${channelId}/`) || path.includes("..")) return response({ error: "PATH_FORBIDDEN" }, 403);
      const { data, error } = await admin.storage.from(BUCKET).createSignedUrl(path, 3600);
      if (error || !data?.signedUrl) return response({ error: "SIGNED_URL_FAILED" }, 500);
      return response({ signedUrl: data.signedUrl, expiresIn: 3600 });
    }

    if (action === "createUploadUrl") {
      await assertNotBlockedByCaller(channelId, channelType, uid, token);
      const name = typeof body?.fileName === "string" ? body.fileName : "media.bin";
      const mime = typeof body?.contentType === "string" ? body.contentType : "";
      const size = Number(body?.size);
      const allowed = new Set(["image/jpeg","image/png","image/webp","image/gif","audio/mp4","audio/aac","audio/mpeg","audio/ogg","audio/wav","audio/webm"]);
      if (!Number.isFinite(size) || size <= 0) return response({ error: "FILE_SIZE_INVALID" }, 400);
      if (size > MAX_BYTES) return response({ error: "FILE_TOO_LARGE_MAX_50MB" }, 413);
      if (!allowed.has(mime)) return response({ error: "FILE_TYPE_NOT_ALLOWED" }, 415);
      const extension = (name.split(".").pop() || "bin").toLowerCase().replace(/[^a-z0-9]/g, "").slice(0, 8) || "bin";
      const path = `groups/${channelId}/${uid}/${crypto.randomUUID()}.${extension}`;
      const { data, error } = await admin.storage.from(BUCKET).createSignedUploadUrl(path, { upsert: false });
      if (error || !data?.signedUrl || !data?.token) {
        console.error("Signed upload URL error", error?.message);
        return response({ error: "UPLOAD_URL_FAILED" }, 500);
      }
      return response({ path, signedUrl: data.signedUrl, token: data.token });
    }
    return response({ error: "ACTION_INVALID" }, 400);
  } catch (error) {
    const message = error instanceof Error ? error.message : "UNKNOWN";
    const status = message.startsWith("AUTH_") ? 401 : message === "NOT_MEMBER" || message === "USER_BLOCKED" ? 403 :
      message.endsWith("_REQUIRED") || message.endsWith("_INVALID") ? 400 : 500;
    console.error("egymt-media error", message);
    return response({ error: message }, status);
  }
});
