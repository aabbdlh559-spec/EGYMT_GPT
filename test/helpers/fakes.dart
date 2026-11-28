import 'dart:async';

import 'package:self_host_group_chat_app/features/data/friends/friend_models.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_backend.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_logic.dart';
import 'package:self_host_group_chat_app/features/data/groups/groups_backend.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

/// Re-reads [read] and emits it again after every [changes] event.
Stream<T> _live<T>(StreamController<void> changes, T Function() read) {
  late StreamController<T> controller;
  StreamSubscription<void>? subscription;
  controller = StreamController<T>(
    onListen: () {
      controller.add(read());
      subscription = changes.stream.listen((_) => controller.add(read()));
    },
    onCancel: () => subscription?.cancel(),
  );
  return controller.stream;
}

/// In-memory groups database that behaves like the Firestore one: groups live in
/// [groups] whether or not anybody is a member, and a user's lists come only from
/// the memberships recorded in [members].
class FakeGroupsBackend implements GroupsBackend {
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final Map<String, GroupEntity> groups = <String, GroupEntity>{};
  final Map<String, Map<String, String>> members = <String, Map<String, String>>{};
  final Map<String, Set<String>> pendingRequests = <String, Set<String>>{};
  final Map<String, Map<String, String>> hidden = <String, Map<String, String>>{};
  final List<String> deleted = <String>[];

  void _notify() => _changes.add(null);

  /// Adds a group. [memberUids] get a "member" record; [owner] gets "owner".
  void addGroup(GroupEntity group, {List<String> memberUids = const <String>[], bool ownerIsMember = true}) {
    groups[group.groupId] = group;
    members[group.groupId] = <String, String>{
      for (final uid in memberUids) uid: 'member',
      if (ownerIsMember && group.uid.isNotEmpty) group.uid: 'owner',
    };
    _notify();
  }

  void addMember(String groupId, String uid) {
    members.putIfAbsent(groupId, () => <String, String>{})[uid] = 'member';
    _notify();
  }

  @override
  Stream<Set<String>> watchMemberGroupIds(String uid) => _live<Set<String>>(
        _changes,
        () => members.entries.where((e) => e.value.containsKey(uid)).map((e) => e.key).toSet(),
      );

  @override
  Stream<GroupEntity?> watchGroup(String groupId) =>
      _live<GroupEntity?>(_changes, () => groups[groupId]);

  @override
  Stream<List<GroupEntity>> watchPublicGroups({required int limit}) => _live<List<GroupEntity>>(
        _changes,
        () => groups.values.where((g) => g.joinMode == 'approval').take(limit).toList(),
      );

  @override
  Future<GroupEntity?> fetchGroup(String groupId) async => groups[groupId];

  @override
  Future<bool> isMember(String groupId, String uid) async =>
      members[groupId]?.containsKey(uid) ?? false;

  @override
  Future<JoinRequestState> joinRequestState(String groupId, String uid) async =>
      (pendingRequests[groupId]?.contains(uid) ?? false)
          ? JoinRequestState.pending
          : JoinRequestState.none;

  @override
  Future<void> sendJoinRequest(String groupId, String uid) async {
    pendingRequests.putIfAbsent(groupId, () => <String>{}).add(uid);
  }

  @override
  Future<void> cancelJoinRequest(String groupId, String uid) async {
    pendingRequests[groupId]?.remove(uid);
  }

  @override
  Future<InviteResult> acceptInvite(String code, String uid) async {
    final group = groups.values.firstWhere((g) => g.groupId == code);
    addMember(group.groupId, uid);
    return InviteResult(groupId: group.groupId, groupName: group.groupName);
  }

  @override
  Future<void> leaveGroup(String groupId, String uid) async {
    if (members[groupId]?[uid] == 'owner') throw StateError('owner cannot leave');
    members[groupId]?.remove(uid);
    _notify();
  }

  @override
  Future<int> restoreOwnerMemberships(String uid) async => 0;

  @override
  Stream<List<HiddenGroup>> watchHiddenGroups(String uid) => _live<List<HiddenGroup>>(
        _changes,
        () => (hidden[uid] ?? <String, String>{})
            .entries
            .map((e) => HiddenGroup(groupId: e.key, groupName: e.value))
            .toList(),
      );

  @override
  Future<void> hideGroup(String uid, GroupEntity group) async {
    hidden.putIfAbsent(uid, () => <String, String>{})[group.groupId] = group.groupName;
    _notify();
  }

  @override
  Future<void> unhideGroup(String uid, String groupId) async {
    hidden[uid]?.remove(groupId);
    _notify();
  }

  @override
  Future<List<GroupMemberInfo>> fetchMembers(String groupId) async => (members[groupId] ?? {})
      .entries
      .map((e) => GroupMemberInfo(uid: e.key, role: e.value, name: e.key))
      .toList();

  @override
  Future<void> transferOwnership(String groupId, String newOwnerUid, {required bool leave}) async {
    final group = groups[groupId]!;
    final oldOwner = group.uid;
    if (members[groupId]?.containsKey(newOwnerUid) != true) {
      throw StateError('new owner must be a member');
    }
    groups[groupId] = GroupEntity(
      groupId: group.groupId,
      groupName: group.groupName,
      uid: newOwnerUid,
      joinMode: group.joinMode,
      category: group.category,
    );
    members[groupId]![newOwnerUid] = 'owner';
    if (leave) {
      members[groupId]!.remove(oldOwner);
    } else {
      members[groupId]![oldOwner] = 'member';
    }
    _notify();
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    groups.remove(groupId);
    members.remove(groupId);
    deleted.add(groupId);
    _notify();
  }
}

/// In-memory friends database. [users] holds every account; [directory] holds the
/// uids that appear in name search (users who hid themselves are not in it).
class FakeFriendsBackend implements FriendsBackend {
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final Map<String, UserEntity> users = <String, UserEntity>{};
  final Set<String> directory = <String>{};
  final Set<String> friendships = <String>{};
  final Map<String, FriendRequest> requests = <String, FriendRequest>{};

  void _notify() => _changes.add(null);

  /// Adds an account. A discoverable one is also listed in the directory.
  void addUser(String uid, String name, {String? publicId, bool discoverable = true}) {
    users[uid] = UserEntity(
      uid: uid,
      name: name,
      publicId: publicId ?? uid.padRight(8, '0').substring(0, 8),
      discoverable: discoverable,
    );
    if (discoverable) directory.add(uid);
    _notify();
  }

  void makeFriends(String a, String b) {
    friendships.add(friendshipId(a, b));
    _notify();
  }

  @override
  Stream<Set<String>> watchFriendUids(String uid) => _live<Set<String>>(_changes, () {
        final result = <String>{};
        for (final id in friendships) {
          final parts = id.split('_');
          if (parts.contains(uid)) result.add(parts.firstWhere((p) => p != uid));
        }
        return result;
      });

  @override
  Stream<UserEntity?> watchUser(String uid) => _live<UserEntity?>(_changes, () => users[uid]);

  @override
  Stream<List<FriendRequest>> watchIncomingRequests(String uid) => _live<List<FriendRequest>>(
      _changes, () => requests.values.where((r) => r.toUid == uid).toList());

  @override
  Stream<List<FriendRequest>> watchOutgoingRequests(String uid) => _live<List<FriendRequest>>(
      _changes, () => requests.values.where((r) => r.fromUid == uid).toList());

  @override
  Future<List<UserEntity>> searchDirectoryByNamePrefix(String prefix, {required int limit}) async =>
      directory
          .map((uid) => users[uid]!)
          .where((u) => u.name.toLowerCase().startsWith(prefix))
          .take(limit)
          .toList();

  @override
  Future<UserEntity?> findUserByPublicId(String publicId) async {
    for (final user in users.values) {
      if (user.publicId == publicId) return user;
    }
    return null;
  }

  @override
  Future<void> sendRequest({required String fromUid, required String toUid}) async {
    requests[friendRequestId(fromUid, toUid)] = FriendRequest(fromUid: fromUid, toUid: toUid);
    _notify();
  }

  @override
  Future<void> acceptRequest({required String myUid, required String fromUid}) async {
    if (!requests.containsKey(friendRequestId(fromUid, myUid))) {
      throw StateError('there is no request to accept');
    }
    friendships.add(friendshipId(myUid, fromUid));
    requests.remove(friendRequestId(fromUid, myUid));
    _notify();
  }

  @override
  Future<void> deleteRequest({required String fromUid, required String toUid}) async {
    requests.remove(friendRequestId(fromUid, toUid));
    _notify();
  }

  @override
  Future<void> removeFriend({required String myUid, required String friendUid}) async {
    friendships.remove(friendshipId(myUid, friendUid));
    _notify();
  }
}
