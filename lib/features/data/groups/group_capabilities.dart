import 'package:self_host_group_chat_app/features/data/groups/group_permissions.dart';

/// Group actions that the PUBLISHED Firestore rules (firestore.rules) do not allow.
///
/// Each flag stays false until its rule change is approved and published
/// (see PROPOSED_FIRESTORE_RULES.md and firestore.rules.proposed). While false, the UI
/// hides the control instead of showing something that would fail.
///
/// Confirmed against firestore.rules:
/// - memberList: members/{id} read is allowed only for the user's own document, so a
///   query over all members is refused.
/// - memberRemoval: members/{id} has `allow delete: if false`.
/// - memberRoleChange: members/{id} update is allowed only for the member's own document,
///   and only with role equal to their computed role.
/// - groupEdit: groups/{id} update is allowed only for lastMessage and creationTime.
/// - messageEdit / messageDelete: groupChatChannel/{id}/messages `allow update, delete: if false`.
/// - leaveGroup and deleteGroup: done through a member self-delete and trusted Cloud
///   Functions, not through direct client writes, so they are on (see below).
class GroupCapabilities {
  static const bool memberList = false;
  static const bool memberRemoval = false;
  static const bool memberRoleChange = false;
  static const bool groupEdit = false;
  static const bool messageEdit = false;
  static const bool messageDelete = false;
  // Leaving uses the member's own delete (allowed for non-owners by the rules) and
  // the `transferOwnership` Cloud Function for owners. Deleting uses the
  // `deleteGroup` Cloud Function. Both functions are in functions/index.js and
  // must be deployed; if they are not, the UI shows a failure message and nothing
  // is changed.
  static const bool leaveGroup = true;
  static const bool deleteGroup = true;
  // Activity reads/writes stay hidden until the proposed activity rule is approved.
  static const bool activityLog = false;
}

/// A snapshot of the flags so logic and tests can use other values than the real ones.
class GroupCapabilitySet {
  final bool memberList;
  final bool memberRemoval;
  final bool memberRoleChange;
  final bool groupEdit;
  final bool messageEdit;
  final bool messageDelete;

  const GroupCapabilitySet({
    this.memberList = GroupCapabilities.memberList,
    this.memberRemoval = GroupCapabilities.memberRemoval,
    this.memberRoleChange = GroupCapabilities.memberRoleChange,
    this.groupEdit = GroupCapabilities.groupEdit,
    this.messageEdit = GroupCapabilities.messageEdit,
    this.messageDelete = GroupCapabilities.messageDelete,
  });
}

/// Decides which group actions are visible. An action is visible only when the rules
/// allow it (capability) AND the user's role allows it (permission).
class GroupActionPolicy {
  final GroupCapabilitySet caps;

  const GroupActionPolicy([this.caps = const GroupCapabilitySet()]);

  /// True when the rules let the client list all members of a group.
  bool get listsMembers => caps.memberList;

  /// True when the client may delete group messages at all (role is checked separately).
  bool get deletesMessages => caps.messageDelete;

  bool canRemoveMember({
    required String actorRole,
    required String targetRole,
    required bool isSelf,
  }) =>
      caps.memberRemoval &&
      GroupPermissions.canRemoveMember(actorRole: actorRole, targetRole: targetRole, isSelf: isSelf);

  bool canChangeRole({
    required String actorRole,
    required String targetRole,
    required bool isSelf,
  }) =>
      caps.memberRoleChange &&
      GroupPermissions.canChangeRole(actorRole: actorRole, targetRole: targetRole, isSelf: isSelf);

  bool canEditDetails({required bool isOwner, required String role}) =>
      caps.groupEdit && (isOwner || role == 'moderator');

  bool canEditMessage({required bool isMine}) => caps.messageEdit && isMine;

  bool canDeleteMessage({required bool isMine, required bool isModerator}) =>
      caps.messageDelete && (isMine || isModerator);
}
