import 'package:self_host_group_chat_app/features/data/groups/group_permissions.dart';

/// Group actions controlled by the rules in firestore.rules.
///
/// The group member roster is enabled because the rules grant roster reads to
/// authenticated group members. Management actions remain disabled until their
/// corresponding rule changes are deployed and verified.
class GroupCapabilities {
  static const bool memberList = true;
  static const bool memberRemoval = false;
  static const bool memberRoleChange = false;
  static const bool groupEdit = false;
  static const bool messageEdit = false;
  static const bool messageDelete = false;
  // Leaving uses the member's own delete (allowed for non-owners by the rules) and
  // the transferOwnership Cloud Function for owners. Deleting uses deleteGroup.
  static const bool leaveGroup = true;
  static const bool deleteGroup = true;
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