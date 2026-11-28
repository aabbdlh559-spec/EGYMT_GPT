import 'package:self_host_group_chat_app/features/data/friends/friend_models.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

/// Everything the friends lists need from the database.
abstract class FriendsBackend {
  /// Uids of users with an accepted friendship with [uid].
  Stream<Set<String>> watchFriendUids(String uid);

  /// Live profile of one user, or null when it cannot be read.
  Stream<UserEntity?> watchUser(String uid);

  Stream<List<FriendRequest>> watchIncomingRequests(String uid);

  Stream<List<FriendRequest>> watchOutgoingRequests(String uid);

  /// Users listed in the public directory whose lower-case name starts with
  /// [prefix]. Hidden users are not in the directory.
  Future<List<UserEntity>> searchDirectoryByNamePrefix(String prefix, {required int limit});

  /// Exact eight-digit ID lookup (unchanged behaviour: it does not depend on the
  /// directory, so it also finds users who hid themselves from browsing).
  Future<UserEntity?> findUserByPublicId(String publicId);

  Future<void> sendRequest({required String fromUid, required String toUid});

  /// Accepting creates the friendship and removes the request.
  Future<void> acceptRequest({required String myUid, required String fromUid});

  /// Declining (recipient) or cancelling (sender) removes the request.
  Future<void> deleteRequest({required String fromUid, required String toUid});

  Future<void> removeFriend({required String myUid, required String friendUid});
}
