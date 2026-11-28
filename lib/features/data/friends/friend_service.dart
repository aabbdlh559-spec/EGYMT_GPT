import 'package:self_host_group_chat_app/features/data/common/stream_utils.dart';
import 'package:self_host_group_chat_app/features/data/friends/friend_models.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_backend.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_logic.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

/// The one place that decides who appears in the friends list and in user search.
class FriendService {
  static const int searchLimit = 25;

  final FriendsBackend backend;

  FriendService(this.backend);

  /// "My friends": profiles are opened only for uids with an accepted friendship.
  Stream<List<UserEntity>> watchFriends(String uid) {
    var friendUids = <String>{};
    final keys = backend.watchFriendUids(uid).map((ids) {
      friendUids = ids;
      return ids;
    });
    return KeyedStreamMerge.merge<UserEntity>(keys: keys, open: backend.watchUser)
        .map((users) => FriendLists.friendsOnly(
              users: users,
              friendUids: friendUids,
              myUid: uid,
            ));
  }

  /// Profiles of the people who sent the user a pending request.
  Stream<List<UserEntity>> watchIncomingSenders(String uid) {
    var senderUids = <String>{};
    final keys = backend.watchIncomingRequests(uid).map((requests) {
      senderUids = requests.map((request) => request.fromUid).toSet();
      return senderUids;
    });
    return KeyedStreamMerge.merge<UserEntity>(keys: keys, open: backend.watchUser)
        .map((users) => FriendLists.friendsOnly(
              users: users,
              friendUids: senderUids,
              myUid: uid,
            ));
  }

  Stream<int> watchIncomingCount(String uid) =>
      backend.watchIncomingRequests(uid).map((requests) => requests.length);

  Stream<FriendRelations> watchRelations(String uid) {
    return StreamCombine.latest3<Set<String>, List<FriendRequest>, List<FriendRequest>,
        FriendRelations>(
      backend.watchFriendUids(uid),
      backend.watchOutgoingRequests(uid),
      backend.watchIncomingRequests(uid),
      (friends, outgoing, incoming) => FriendRelations(
        myUid: uid,
        friendUids: friends,
        sentTo: outgoing.map((request) => request.toUid).toSet(),
        receivedFrom: incoming.map((request) => request.fromUid).toSet(),
      ),
    );
  }

  /// Finds users to add. An exact eight-digit ID is looked up directly; anything
  /// else is a name search over the public directory only.
  Future<List<UserEntity>> search(String myUid, String input) async {
    final query = UserSearchQuery.parse(input);
    if (query.isEmpty) return <UserEntity>[];
    final List<UserEntity> found;
    if (query.isIdLookup) {
      final user = await backend.findUserByPublicId(query.publicId!);
      found = user == null ? <UserEntity>[] : <UserEntity>[user];
    } else {
      found = await backend.searchDirectoryByNamePrefix(
        query.normalizedName,
        limit: searchLimit,
      );
    }
    return FriendLists.searchResults(candidates: found, myUid: myUid);
  }

  Future<void> sendRequest(String myUid, String otherUid) {
    if (myUid == otherUid) {
      throw ArgumentError('You cannot send a friend request to yourself');
    }
    return backend.sendRequest(fromUid: myUid, toUid: otherUid);
  }

  Future<void> acceptRequest(String myUid, String fromUid) =>
      backend.acceptRequest(myUid: myUid, fromUid: fromUid);

  Future<void> declineRequest(String myUid, String fromUid) =>
      backend.deleteRequest(fromUid: fromUid, toUid: myUid);

  Future<void> cancelRequest(String myUid, String toUid) =>
      backend.deleteRequest(fromUid: myUid, toUid: toUid);

  Future<void> removeFriend(String myUid, String friendUid) =>
      backend.removeFriend(myUid: myUid, friendUid: friendUid);
}
