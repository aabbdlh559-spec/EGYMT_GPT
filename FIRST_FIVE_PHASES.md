# First Five Product Phases — Implementation Batch

Base: `phase2-group-chat-admin` at `797223812de9de87654429f223c532c552ccd82f`.

This is a tracking plan, not a claim that these features are complete. Work is to be implemented and verified in small commits on this branch. Do not merge until code review, CI, and Firebase/device checks are complete.

## Phase 1 — Messaging
- Verify group reply previews, edit/delete UI and data paths.
- Complete private-chat send/receive, reply, edit/delete, copy, forward, pin, search, delivery/read status, typing, retry and reconnect behavior.
- Add focused unit tests for message rules and serialization.
- Check that group and private chat paths do not share incompatible schemas.

## Phase 2 — Groups and moderation
- Complete group create/edit, membership join/leave, member roster, owner/moderator controls and permission checks.
- Ensure the UI waits for a successful join before opening the group.
- Review Firestore authorization against every action. Keep proposed rules separate until explicitly approved for deployment.
- Group photo selection is not considered complete until a durable upload destination is available.

## Phase 3 — Media and files
- Inventory existing image-picker and Firebase Storage code.
- Implement image/video/file/voice message UI and metadata only where a safe, durable storage backend is available.
- Firebase Storage currently requires a billing-plan decision. Do not enable Blaze, upload billing resources, or introduce a paid third-party service without explicit approval.
- Until storage is approved, do not represent local-only files or temporary device paths as messages delivered to other users.

## Phase 4 — Accounts and notifications
- Verify email/password, guest continuation/linking, password reset and sign-out flows.
- Google sign-in requires Firebase Google provider plus Android OAuth/SHA configuration; do not invent credentials.
- Audit profile update/photo behavior and ensure writes are awaited and errors shown.
- Inventory in-app and push notification support. FCM requires platform configuration and user permission; do not claim push delivery before device testing.

## Phase 5 — UX, accessibility and stability
- Arabic RTL review across home, users, groups, profile and both chat types.
- Consistent loading, empty, error, retry and offline states.
- Keyboard behavior, scrolling, long-message layout, small-screen responsiveness and accessible labels.
- Remove dead/duplicate flows only after references are verified.
- Add regression tests and run analyze, tests and Android debug build.

## Release gates
1. CI success is necessary but not sufficient.
2. No Firestore rules deployment without explicit user approval.
3. No paid Firebase/third-party service activation without explicit user approval.
4. No APK download requested until the user confirms the batch is ready.
5. Keep `EGYMT-V2` untouched; all work remains in `EGYMT-V3`.
