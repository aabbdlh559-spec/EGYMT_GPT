import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';

/// State of the current user's join request for one group.
enum JoinRequestState { none, pending, rejected, approved }

/// A group the user chose to hide from their own list. They stay members.
class HiddenGroup {
  final String groupId;
  final String groupName;

  const HiddenGroup({required this.groupId, required this.groupName});
}

/// Result of using an invite code.
class InviteResult {
  final String groupId;
  final String groupName;

  const InviteResult({required this.groupId, required this.groupName});
}

/// One member of a group, as shown when choosing a new owner.
class GroupMemberInfo {
  final String uid;
  final String role;
  final String name;

  const GroupMemberInfo({required this.uid, required this.role, this.name = ''});
}

/// Everything the group lists need from the database. The Firestore version is
/// in `firestore_groups_backend.dart`; tests use an in-memory version.
abstract class GroupsBackend {
  /// Ids of the groups the user is a member of (from their membership documents).
  Stream<Set<String>> watchMemberGroupIds(String uid);

  /// Live data for one group, or null when it does not exist or cannot be read.
  Stream<GroupEntity?> watchGroup(String groupId);

  /// Public (request-to-join) groups for discovery. Never includes private ones.
  Stream<List<GroupEntity>> watchPublicGroups({required int limit});

  /// One group by its identifier, or null when missing or not readable.
  Future<GroupEntity?> fetchGroup(String groupId);

  Future<bool> isMember(String groupId, String uid);

  Future<JoinRequestState> joinRequestState(String groupId, String uid);

  Future<void> sendJoinRequest(String groupId, String uid);

  Future<void> cancelJoinRequest(String groupId, String uid);

  Future<InviteResult> acceptInvite(String code, String uid);

  /// Removes the user's own membership. Owners cannot leave this way.
  Future<void> leaveGroup(String groupId, String uid);

  /// Adds the owner's own membership record to public groups they created that
  /// lack one (very old groups), so those groups show up in "My groups". It only
  /// adds missing records; nothing is changed or removed. Returns how many were added.
  Future<int> restoreOwnerMemberships(String uid);

  /// Groups the user hid from "My groups" (a private per-user list).
  Stream<List<HiddenGroup>> watchHiddenGroups(String uid);

  Future<void> hideGroup(String uid, GroupEntity group);

  Future<void> unhideGroup(String uid, String groupId);

  /// Members of a group. Only a member of the group can read this.
  Future<List<GroupMemberInfo>> fetchMembers(String groupId);

  /// Hands the group to [newOwnerUid] (who must be a member) and, when [leave] is
  /// true, removes the previous owner's membership. Done by a trusted backend
  /// function so the group never ends up with no owner or two owners.
  Future<void> transferOwnership(String groupId, String newOwnerUid, {required bool leave});

  /// Deletes the group and its known Firestore subcollections in retryable
  /// batches. Firestore security rules enforce owner-only access; no paid
  /// Cloud Functions deployment is required for this operation.
  Future<void> deleteGroup(String groupId);
}
