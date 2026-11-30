# EGYMT push notifications

The `egymt-notifications` Edge Function verifies the caller's Firebase ID token, checks the committed Firestore message and channel membership, then sends FCM HTTP v1 notifications to the other participants' registered devices.

## Required server secret

The function is deployed with Supabase JWT verification disabled because EGYMT authenticates with Firebase Auth. The function independently verifies every Firebase ID token against Google's Firebase Auth signing keys. Never remove that verification.

To enable actual delivery:

1. In Firebase Console, open project `egymt-5d3ac` → Project settings → Service accounts.
2. Generate a private key for the Firebase service account and download the JSON file.
3. Ensure the service account has permission to read Firestore documents and send Firebase Cloud Messaging messages. The Firebase Admin role is sufficient; otherwise grant the least-privilege Firestore and FCM roles.
4. In Google Cloud Console for the same project, ensure the Firebase Cloud Messaging API is enabled.
5. In Supabase Dashboard, open project `fuzlwbctrzzkjxmrbiwl` → Edge Functions → Secrets and add:
   - Name: `FIREBASE_SERVICE_ACCOUNT_JSON`
   - Value: the complete contents of the downloaded service-account JSON file.
6. Keep the JSON private. Do not send it in chat, commit it to GitHub, put it in the Flutter app, or store it in Firestore.

No Firebase Blaze upgrade or Firebase Cloud Functions deployment is used by this implementation. The Supabase Edge Function uses the service account only on the server.

## Message dispatch

The Flutter app calls this function only after a message write succeeds. The function checks the message sender and channel membership directly in Firestore before sending. A Firestore dispatch marker prevents the same message from generating duplicate push notifications.

The function accepts `channelType` (`direct` or `group`), `channelId`, and `messageId`. The bearer token must be a Firebase ID token. The public Supabase publishable key is sent as `apikey`; no Supabase secret key is embedded in the app.
