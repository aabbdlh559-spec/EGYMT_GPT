# EGYMT trusted group operations

This directory holds the callable Cloud Functions (v2, `onCall`, Node 20) that perform group operations the client must not do itself. Both use the Firebase Admin SDK and check the authenticated caller against the group owner (`groups/{groupId}.uid`).

## Functions in `index.js`

| Function | Called from the app as | Purpose |
|---|---|---|
| `deleteGroup` | Optional administrative fallback; the current app no longer calls it | Owner only. Uses the Admin SDK to recursively delete the group channel, invites, hidden-group references for all users, and the group document. Useful for complete cleanup of cross-user hidden references, but requires Blaze. |
| `transferOwnership` | `httpsCallable('transferOwnership')` with `{ groupId, newOwnerUid, leave }` | Owner only. In one transaction: sets `groups.uid` to the new owner, gives the new owner the `owner` role, and either removes the old owner's membership (`leave: true`) or demotes them to `member`. The new owner must already be a member, so a group is never left without an owner. |

The two names above are exactly the exports in `index.js` and the names used in `lib/features/data/groups/firestore_groups_backend.dart`.

## Deployment prerequisites

- Firebase CLI installed and logged in (`firebase login`).
- Cloud Functions enabled for the project (Blaze plan is required by Firebase).
- Confirm the target project first: `firebase use` (or pass `--project <id>`).
- Install dependencies once: `cd functions && npm install`.
- Optional syntax check: `cd functions && npm run lint` (`node --check index.js`).

## Deploy

Run from the repository root (where `firebase.json` is).

Both functions:

```sh
firebase deploy --only functions:deleteGroup,functions:transferOwnership
```

One function only:

```sh
firebase deploy --only functions:deleteGroup
firebase deploy --only functions:transferOwnership
```

Everything in `functions/`:

```sh
firebase deploy --only functions
```

Firestore rules are deployed separately and are not part of the commands above:

```sh
firebase deploy --only firestore:rules
```

## Notes

- The app's current "Delete group" action uses owner-only Firestore batch deletes and does not require Cloud Functions or Blaze. It removes the group's known subcollections, invites, and the current owner's hidden reference. Other users' hidden-group references remain private and may persist as harmless stale entries; the optional Admin SDK function can remove those globally on Blaze.
- "Transfer ownership and leave" still calls the trusted `transferOwnership` function and therefore requires that function to be deployed on a Blaze-enabled project.
- Callables require a signed-in user; unauthenticated calls are rejected.
- Do not deploy as part of the Flutter CI workflow.
