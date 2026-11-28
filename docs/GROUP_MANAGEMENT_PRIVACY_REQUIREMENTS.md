# EGYMT Group Management & Privacy — Accepted Requirements

This specification is accepted for EGYMT-V4. Implement on the feature branch
`feature/group-management-privacy` in small verified stages. Do not change the
Firebase project's live Firestore rules or publish any rules from this repository
without the owner's explicit approval.

## Join and discovery modes (owner-configurable per group)
- `invite_only`: group is not discoverable; users can enter only through a valid invite.
- `request_to_join`: group may appear in discovery; users submit a pending request.
- Owner or moderator may approve/decline requests. Approval creates membership.
- No self-join or automatic membership creation from opening a group.
- Mode may be changed by owner; moderators may not change it unless explicitly granted.

## Membership and message privacy
- Store a server-authoritative membership start timestamp for every member.
- Newly approved/invited members may read only messages created at or after their
  current membership start time. Old messages must be denied by Firestore rules,
  not merely hidden in UI.
- Removing a member revokes access to new group data and messages.
- If a removed user rejoins, use a fresh membership start timestamp; do not restore
  access to earlier messages.
- Message queries must include the membership-time lower bound and be validated by
  rules. Verify query/rules behavior with emulator or tests before publishing.
- Existing group creator remains owner; owner cannot be removed or demoted by a moderator.

## Invitations and join requests
- Owner/moderators can create invite links/codes.
- Invite may have optional expiration and max-use count; creator can revoke it.
- Invites are validated atomically and cannot be reused beyond limits.
- Request-to-join requests remain pending until owner/moderator decision.
- Avoid exposing private group details to non-members in invite-only mode.

## Hide group
- Owner/moderator can hide a group from their own group list.
- Hide is per-user and does not hide it for other members or remove membership.
- Provide a way to view and unhide hidden groups.

## Group administration
- Owner/moderator may edit group name and image (subject to role policy).
- Owner may appoint/remove moderators and remove members.
- Moderators may remove regular members but cannot remove/demote the owner or
  manage other moderators unless the owner explicitly enables that policy.
- Owner alone can delete the group.
- Deletion requires confirmation and must remove group data, messages, memberships,
  invites, join requests, and related per-group metadata. Use a safe server-side or
  batched deletion strategy; do not leave orphaned data.

## Additional accepted settings
- Read-only/announcement mode: only owner/moderators can send; members can read.
- Group settings define who can edit name/image and who can send messages.
- Member activity/join history visible to authorized group administrators only.
- Members who leave or are removed lose access; rejoining starts a new message
  visibility window.

## Implementation and release safeguards
- Preserve existing app identity, schema compatibility, and working features.
- Do not publish Firestore rules automatically.
- Keep proposed rules separate from live rules; clearly explain privacy implications.
- Implement UI and rules together; never show a control whose backend permission is
  absent.
- Add tests for invite-only/request mode, approval, no self-join, message history
  boundary, hide/unhide, read-only mode, role restrictions, and owner-only deletion.
- Do not generate a test APK until the implementation batch is ready; build once
  after checks to conserve the user's internet.
