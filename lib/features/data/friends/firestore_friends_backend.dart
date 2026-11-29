import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:self_host_group_chat_app/features/data/friends/friend_models.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_backend.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_logic.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/user_model.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

/// Firestore implementation. Data model:
/// - `friendships/{sortedUidA_sortedUidB}` { members: [a, b], createdAt }, one per pair;
/// - `friendRequests/{fromUid_toUid}` { fromUid, toUid, createdAt }, only while pending;
/// - `userDirectory/{uid}`: public search entry of users who allow discovery.
class FirestoreFriendsBackend implements FriendsBackend {
  final FirebaseFirestore db;

  FirestoreFriendsBackend(this.db);

  CollectionReference<Map<String, dynamic>> get _friendships => db.collection('friendships');
  CollectionReference<Map<String, dynamic>> get _requests => db.collection('friendRequests');

  @override
  Stream<Set<String>> watchFriendUids(String uid) {
    return _friendships.where('members', arrayContains: uid).snapshots().map((snapshot) {
      final result = <String>{};
      for (final doc in snapshot.docs) {
        final members = doc.data()['members'];
        if (members is! List) continue;
        for (final member in members) {
          if (member is String && member != uid) result.add(member);
        }
      }
      return result;
    });
  }

  @override
  Stream<UserEntity?> watchUser(String uid) {
    return db.collection('users').doc(uid).snapshots().map<UserEntity?>(
          (doc) => doc.exists ? UserModel.fromSnapshot(doc) : null,
        );
  }

  List<FriendRequest> _toRequests(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final result = <FriendRequest>[];
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final from = data['fromUid'];
      final to = data['toUid'];
      if (from is! String || to is! String) continue;
      final created = data['createdAt'];
      result.add(FriendRequest(
        fromUid: from,
        toUid: to,
        createdAt: created is Timestamp ? created.toDate() : null,
      ));
    }
    return result;
  }

  @override
  Stream<List<FriendRequest>> watchIncomingRequests(String uid) =>
      _requests.where('toUid', isEqualTo: uid).snapshots().map(_toRequests);

  @override
  Stream<List<FriendRequest>> watchOutgoingRequests(String uid) =>
      _requests.where('fromUid', isEqualTo: uid).snapshots().map(_toRequests);

  @override
  Future<List<UserEntity>> searchDirectoryByNamePrefix(String prefix, {required int limit}) async {
    final snapshot = await db
        .collection('userDirectory')
        .orderBy('nameLower')
        .startAt([prefix])
        .endAt(['$prefix\uf8ff'])
        .limit(limit)
        .get();
    return snapshot.docs.map<UserEntity>((doc) => UserModel.fromSnapshot(doc)).toList();
  }

  @override
  Future<UserEntity?> findUserByPublicId(String publicId) async {
    final snapshot = await db
        .collection('users')
        .where('publicId', isEqualTo: publicId)
        .limit(1)
        .get();
    if (snapshot.docs.isEmpty) return null;
    return UserModel.fromSnapshot(snapshot.docs.first);
  }

  /// Idempotent request write: tapping Add again while a request is already
  /// pending does not attempt a forbidden update of an existing request doc.
  @override
  Future<void> sendRequest({required String fromUid, required String toUid}) async {
    if (fromUid.isEmpty || toUid.isEmpty || fromUid == toUid) {
      throw ArgumentError('Invalid friend request participants');
    }
    final ref = _requests.doc(friendRequestId(fromUid, toUid));
    // A transaction read of a missing friendRequests document is denied by
    // the current rules (reads are allowed only when the stored fromUid/toUid
    // identifies the signed-in user). Create directly instead. If a pending
    // request already exists, the rules deny an overwrite; verify that it is
    // the same request and treat that case as idempotent.
    try {
      await ref.set({
        'fromUid': fromUid,
        'toUid': toUid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied') rethrow;
      try {
        final existing = await ref.get();
        final data = existing.data();
        if (existing.exists &&
            data?['fromUid'] == fromUid &&
            data?['toUid'] == toUid) {
          return;
        }
      } on FirebaseException {
        // Preserve the original write error below.
      }
      rethrow;
    }
  }

  @override
  Future<void> acceptRequest({required String myUid, required String fromUid}) {
    final members = <String>[myUid, fromUid]..sort();
    final batch = db.batch();
    batch.set(_friendships.doc(friendshipId(myUid, fromUid)), {
      'members': members,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.delete(_requests.doc(friendRequestId(fromUid, myUid)));
    return batch.commit();
  }

  @override
  Future<void> deleteRequest({required String fromUid, required String toUid}) =>
      _requests.doc(friendRequestId(fromUid, toUid)).delete();

  @override
  Future<void> removeFriend({required String myUid, required String friendUid}) =>
      _friendships.doc(friendshipId(myUid, friendUid)).delete();
}