import 'dart:async';

import 'package:self_host_group_chat_app/features/data/common/stream_utils.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_lists.dart';
import 'package:self_host_group_chat_app/features/data/groups/groups_backend.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';

/// Group documents opened for a user's memberships, with the membership ids they
/// came from. Used so every list applies [GroupLists] to the same pair.
class _MemberGroups {
  final List<GroupEntity> groups;
  final Set<String> memberIds;

  const _MemberGroups(this.groups, this.memberIds);
}

/// The one place that decides which groups a user sees where.
///
/// - [watchMyGroups]: only groups the user is a member of (minus ones they hid).
/// - [watchManagedGroups]: member groups that the user owns.
/// - [watchDiscoverableGroups]: public groups the user could ask to join.
///
/// Group documents are opened only for ids found in the user's own membership
/// records, so a group the user is not part of is never read for "My groups".
class GroupService {
  final GroupsBackend backend;

  GroupService(this.backend);

  Stream<_MemberGroups> _watchMemberGroups(String uid) {
    var memberIds = <String>{};
    final keys = backend.watchMemberGroupIds(uid).map((ids) {
      memberIds = ids;
      return ids;
    });
    return KeyedStreamMerge.merge<GroupEntity>(keys: keys, open: backend.watchGroup)
        .map((groups) => _MemberGroups(groups, memberIds));
  }

  Stream<List<GroupEntity>> watchMyGroups(String uid) {
    // If the hidden-groups list cannot be read, nothing is treated as hidden;
    // "My groups" must still work.
    final hidden = backend
        .watchHiddenGroups(uid)
        .map((list) => list.map((group) => group.groupId).toSet())
        .transform(StreamTransformer<Set<String>, Set<String>>.fromHandlers(
      handleError: (error, stackTrace, sink) => sink.add(<String>{}),
    ));
    return StreamCombine.latest2<_MemberGroups, Set<String>, List<GroupEntity>>(
      _watchMemberGroups(uid),
      hidden,
      (member, hiddenIds) => GroupLists.mine(
        groups: member.groups,
        memberGroupIds: member.memberIds,
        hiddenGroupIds: hiddenIds,
      ),
    );
  }

  Stream<List<GroupEntity>> watchManagedGroups(String uid) {
    return _watchMemberGroups(uid).map((member) => GroupLists.managed(
          groups: member.groups,
          memberGroupIds: member.memberIds,
          uid: uid,
        ));
  }

  Stream<List<GroupEntity>> watchDiscoverableGroups(String uid, {int limit = 60}) {
    return StreamCombine.latest2<Set<String>, List<GroupEntity>, List<GroupEntity>>(
      backend.watchMemberGroupIds(uid),
      backend.watchPublicGroups(limit: limit),
      (memberIds, candidates) =>
          GroupLists.discoverable(candidates: candidates, memberGroupIds: memberIds),
    );
  }

  /// Repairs very old groups whose owner has no membership record (see
  /// [GroupsBackend.restoreOwnerMemberships]). Never throws: "My groups" must
  /// work even when this cannot run.
  Future<int> restoreOwnerMemberships(String uid) async {
    try {
      return await backend.restoreOwnerMemberships(uid);
    } catch (_) {
      return 0;
    }
  }

  Stream<List<HiddenGroup>> watchHiddenGroups(String uid) =>
      backend.watchHiddenGroups(uid);

  Future<void> hideGroup(String uid, GroupEntity group) =>
      backend.hideGroup(uid, group);

  Future<void> unhideGroup(String uid, String groupId) =>
      backend.unhideGroup(uid, groupId);

  /// A member leaves a group. The owner cannot leave this way: they must hand the
  /// group to someone else ([transferOwnershipAndLeave]) or delete it.
  Future<void> leaveGroup(GroupEntity group, String uid) {
    if (group.uid == uid) {
      return Future<void>.error(
          StateError('The owner must transfer ownership or delete the group'));
    }
    return backend.leaveGroup(group.groupId, uid);
  }

  Future<List<GroupMemberInfo>> membersOf(String groupId) => backend.fetchMembers(groupId);

  /// Owner leaves by choosing the next owner, who must be another member.
  Future<void> transferOwnershipAndLeave(String groupId, String newOwnerUid) =>
      backend.transferOwnership(groupId, newOwnerUid, leave: true);

  Future<void> deleteGroup(String groupId) => backend.deleteGroup(groupId);

  /// Look a group up by its identifier. A private group is returned only to its
  /// members; everybody else gets null, as if it did not exist.
  Future<GroupEntity?> findGroupById(String groupId, String uid) async {
    final id = groupId.trim();
    if (id.isEmpty || id.contains('/')) return null;
    final group = await backend.fetchGroup(id);
    if (group == null) return null;
    if (group.joinMode == 'inviteOnly' && !await backend.isMember(id, uid)) {
      return null;
    }
    return group;
  }
}
