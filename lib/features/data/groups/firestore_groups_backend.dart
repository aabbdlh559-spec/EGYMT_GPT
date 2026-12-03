import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:self_host_group_chat_app/features/data/common/stream_utils.dart';
import 'package:self_host_group_chat_app/features/data/groups/groups_backend.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/group_model.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';

/// Firestore implementation. Every query here matches what firestore.rules allows:
/// - memberships are read through the collection-group query limited to `uid == me`;
/// - public groups are read with `joinMode == 'approval'` (or a missing joinMode);
/// - a private group document is read only by its members.
class FirestoreGroupsBackend implements GroupsBackend {
  final FirebaseFirestore db;
  final FirebaseFunctions? _functions;

  FirestoreGroupsBackend(this.db, {FirebaseFunctions? functions}) : _functions = functions;

  FirebaseFunctions get _fn => _functions ?? FirebaseFunctions.instance;

  CollectionReference<Map<String, dynamic>> get _groups => db.collection('groups');

  DocumentReference<Map<String, dynamic>> _member(String groupId, String uid) =>
      db.collection('groupChatChannel').doc(groupId).collection('members').doc(uid);

  DocumentReference<Map<String, dynamic>> _request(String groupId, String uid) =>
      db.collection('groupChatChannel').doc(groupId).collection('joinRequests').doc(uid);

  StreamTransformer<Set<String>, Set<String>> _membershipErrorFallback() {
    var hasReceivedValue = false;
    return StreamTransformer<Set<String>, Set<String>>.fromHandlers(
      handleData: (value, sink) {
        hasReceivedValue = true;
        sink.add(value);
      },
      handleError: (error, stackTrace, sink) {
        print('[EGYMT groups] membership collectionGroup query failed: $error');
        // StreamCombine needs an initial value from every source. On an initial
        // query failure, emit an empty baseline so the page can finish loading.
        // After a successful snapshot, preserve the last known membership set.
        if (!hasReceivedValue) {
          hasReceivedValue = true;
          sink.add(<String>{});
        }
      },
    );
  }

  @override
  Stream<Set<String>> watchMemberGroupIds(String uid) {
    // The collection-group membership query is the source of truth for groups
    // joined by invitation/approval. If Firestore rejects that query (for
    // example because the deployed rules/index are out of sync), keep the
    // user's own public groups visible rather than failing the whole page.
    final memberships = db
        .collectionGroup('members')
        .where('uid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => doc.reference.parent.parent?.id)
            .whereType<String>()
            .toSet())
        .transform(_membershipErrorFallback());

    // Owner-created approval groups can be safely queried by owner and
    // joinMode: the Firestore rules allow reads of approval groups. This is a
    // secure fallback for the creator's own groups only; invite-only groups
    // still require the membership query and are never exposed by this query.
    final ownedApprovalGroups = _groups
        .where('uid', isEqualTo: uid)
        .where('joinMode', isEqualTo: 'approval')
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => doc.id).toSet())
        .transform(StreamTransformer<Set<String>, Set<String>>.fromHandlers(
      handleError: (error, stackTrace, sink) {
        print('[EGYMT groups] owned approval groups query failed: $error');
        sink.add(<String>{});
      },
    ));

    return StreamCombine.latest2<Set<String>, Set<String>, Set<String>>(
      memberships,
      ownedApprovalGroups,
      (memberIds, ownedIds) => <String>{...memberIds, ...ownedIds},
    );
  }

  @override
  Stream<GroupEntity?> watchGroup(String groupId) {
    return _groups.doc(groupId).snapshots().map<GroupEntity?>(
          (doc) => doc.exists ? GroupModel.fromSnapshot(doc) : null,
        );
  }

  @override
  Stream<List<GroupEntity>> watchPublicGroups({required int limit}) {
    List<GroupEntity> toGroups(QuerySnapshot<Map<String, dynamic>> snapshot) =>
        snapshot.docs.map((doc) => GroupModel.fromSnapshot(doc)).toList();

    final approval = _groups
        .where('joinMode', isEqualTo: 'approval')
        .limit(limit)
        .snapshots()
        .map(toGroups);
    // Older public groups may have no joinMode. If that query is refused, the
    // approval-mode groups still work.
    final legacy = _groups
        .where('joinMode', isNull: true)
        .limit(limit)
        .snapshots()
        .map(toGroups)
        .transform(StreamTransformer<List<GroupEntity>, List<GroupEntity>>.fromHandlers(
      handleError: (error, stackTrace, sink) => sink.add(<GroupEntity>[]),
    ));
    return StreamCombine.latest2<List<GroupEntity>, List<GroupEntity>, List<GroupEntity>>(
      approval,
      legacy,
      (a, b) => <GroupEntity>[...a, ...b],
    );
  }

  @override
  Future<GroupEntity?> fetchGroup(String groupId) async {
    try {
      final doc = await _groups.doc(groupId).get();
      return doc.exists ? GroupModel.fromSnapshot(doc) : null;
    } on FirebaseException catch (error) {
      // A private group the user cannot read is reported as "not found".
      if (error.code == 'permission-denied') return null;
      rethrow;
    }
  }

  @override
  Future<bool> isMember(String groupId, String uid) async {
    try {
      return (await _member(groupId, uid).get()).exists;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') return false;
      rethrow;
    }
  }

  @override
  Future<JoinRequestState> joinRequestState(String groupId, String uid) async {
    try {
      final doc = await _request(groupId, uid).get();
      if (!doc.exists) return JoinRequestState.none;
      switch (doc.data()?['status']) {
        case 'pending':
          return JoinRequestState.pending;
        case 'approved':
          return JoinRequestState.approved;
        case 'rejected':
          return JoinRequestState.rejected;
      }
      return JoinRequestState.none;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') return JoinRequestState.none;
      rethrow;
    }
  }

  @override
  Future<void> sendJoinRequest(String groupId, String uid) async {
    final ref = _request(groupId, uid);
    // A transaction makes repeated taps and simultaneous submissions
    // idempotent: an existing pending request is not rewritten as a create.
    await db.runTransaction((transaction) async {
      final existing = await transaction.get(ref);
      if (existing.exists) {
        switch (existing.data()?['status']) {
          case 'pending':
          case 'approved':
            return;
          case 'rejected':
            // A rejected request may be submitted again with a fresh timestamp.
            transaction.update(ref, {
              'status': 'pending',
              'requestedAt': FieldValue.serverTimestamp(),
            });
            return;
          default:
            throw StateError('This join request cannot be resubmitted.');
        }
      }

      transaction.set(ref, {
        'uid': uid,
        'groupId': groupId,
        'status': 'pending',
        'requestedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> cancelJoinRequest(String groupId, String uid) =>
      _request(groupId, uid).delete();

  @override
  Future<InviteResult> acceptInvite(String code, String uid) async {
    final inviteRef = db.collection('groupInvites').doc(code);
    String? acceptedGroupId;
    await db.runTransaction((transaction) async {
      final inviteSnapshot = await transaction.get(inviteRef);
      if (!inviteSnapshot.exists) throw StateError('Invite not found');
      final invite = inviteSnapshot.data()!;
      final groupId = invite['groupId'] as String?;
      final expiresAt = invite['expiresAt'];
      final uses = invite['uses'];
      final maxUses = invite['maxUses'];
      if (groupId == null ||
          invite['revoked'] != false ||
          expiresAt is! Timestamp ||
          !expiresAt.toDate().isAfter(DateTime.now()) ||
          uses is! int ||
          maxUses is! int ||
          uses >= maxUses) {
        throw StateError('Invite expired or unavailable');
      }
      // The private group document is hidden from non-members, so only the
      // membership is checked here; the rules verify that the group exists.
      final memberRef = _member(groupId, uid);
      final memberSnapshot = await transaction.get(memberRef);
      if (memberSnapshot.exists) throw StateError('Already a member');
      transaction.update(inviteRef, {'uses': uses + 1});
      transaction.set(memberRef, {
        'uid': uid,
        'role': 'member',
        'joinedAt': FieldValue.serverTimestamp(),
        'inviteCode': code,
      });
      acceptedGroupId = groupId;
    });
    final groupId = acceptedGroupId!;
    // Now that the user is a member, the group name can be read.
    final group = await fetchGroup(groupId);
    return InviteResult(groupId: groupId, groupName: group?.groupName ?? '');
  }

  @override
  Future<void> leaveGroup(String groupId, String uid) =>
      _member(groupId, uid).delete();

  @override
  Future<int> restoreOwnerMemberships(String uid) async {
    // Only public groups can be listed this way: a private group without any
    // membership is unreadable for everybody, including its owner.
    final owned = await _groups
        .where('uid', isEqualTo: uid)
        .where('joinMode', isEqualTo: 'approval')
        .get();
    var restored = 0;
    for (final doc in owned.docs) {
      final memberRef = _member(doc.id, uid);
      if ((await memberRef.get()).exists) continue;
      // Owners joined when they created the group, so the record keeps that time
      // and the owner keeps seeing the whole history of their own group.
      final created = doc.data()['creationTime'];
      await memberRef.set({
        'uid': uid,
        'role': 'owner',
        'joinedAt': created is Timestamp ? created : FieldValue.serverTimestamp(),
      });
      restored++;
    }
    return restored;
  }

  CollectionReference<Map<String, dynamic>> _hidden(String uid) =>
      db.collection('users').doc(uid).collection('hiddenGroups');

  @override
  Stream<List<HiddenGroup>> watchHiddenGroups(String uid) {
    return _hidden(uid).snapshots().map((snapshot) => snapshot.docs.map((doc) {
          final name = doc.data()['groupName'];
          return HiddenGroup(
            groupId: doc.id,
            groupName: name is String && name.isNotEmpty ? name : doc.id,
          );
        }).toList());
  }

  @override
  Future<void> hideGroup(String uid, GroupEntity group) {
    return _hidden(uid).doc(group.groupId).set({
      'groupId': group.groupId,
      'groupName': group.groupName,
      'hiddenAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> unhideGroup(String uid, String groupId) =>
      _hidden(uid).doc(groupId).delete();

  @override
  Future<List<GroupMemberInfo>> fetchMembers(String groupId) async {
    final snapshot = await db
        .collection('groupChatChannel')
        .doc(groupId)
        .collection('members')
        .get();
    final result = <GroupMemberInfo>[];
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final memberUid = data['uid'] is String ? data['uid'] as String : doc.id;
      final role = data['role'] is String ? data['role'] as String : 'member';
      var name = '';
      try {
        final profile = await db.collection('users').doc(memberUid).get();
        final value = profile.data()?['name'];
        if (value is String) name = value;
      } catch (_) {
        // A name that cannot be read just shows as empty.
      }
      result.add(GroupMemberInfo(uid: memberUid, role: role, name: name));
    }
    return result;
  }

  @override
  Future<void> transferOwnership(String groupId, String newOwnerUid, {required bool leave}) async {
    await _fn.httpsCallable('transferOwnership').call(<String, dynamic>{
      'groupId': groupId,
      'newOwnerUid': newOwnerUid,
      'leave': leave,
    });
  }

  /// Deletes the group from the client using owner-only Firestore rules.
  ///
  /// This deliberately avoids requiring a paid Cloud Functions deployment.
  /// Each stage is safe to retry: the parent group document is deleted last,
  /// so a partial failure leaves enough metadata for the owner to retry.
  Future<void> _deleteDocuments(
    Iterable<DocumentReference<Map<String, dynamic>>> references,
  ) async {
    final refs = references.toList(growable: false);
    for (var offset = 0; offset < refs.length; offset += 400) {
      final batch = db.batch();
      final end = (offset + 400 < refs.length) ? offset + 400 : refs.length;
      for (final ref in refs.sublist(offset, end)) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }

  Future<void> _deleteQuery(Query<Map<String, dynamic>> query) async {
    // Re-query the first page after each batch; deleted documents fall out of
    // the result, so this works without offsets and remains safe to retry.
    while (true) {
      final page = await query.limit(400).get();
      if (page.docs.isEmpty) return;
      await _deleteDocuments(page.docs.map((doc) => doc.reference));
    }
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('Sign in before deleting this group.');
    }

    final groupRef = _groups.doc(groupId);
    final groupSnapshot = await groupRef.get();
    if (!groupSnapshot.exists) return;

    if (groupSnapshot.data()?['uid'] != uid) {
      throw StateError('Only the group owner can delete this group.');
    }

    // Freeze new joins, posts, reactions and invites before cleaning children.
    // Keep this marker if a batch fails so the owner can safely retry deletion.
    if (groupSnapshot.data()?['deleting'] != true) {
      await groupRef.update({'deleting': true});
    }

    final channelRef = db.collection('groupChatChannel').doc(groupId);

    // Remove invites while the owner and group metadata are still present.
    await _deleteQuery(
      db.collection('groupInvites').where('groupId', isEqualTo: groupId),
    );

    // Hidden-group entries are private to each user; the owner can clean
    // their own reference, while other users' entries remain private.
    final ownHiddenRef = _hidden(uid).doc(groupId);
    if ((await ownHiddenRef.get()).exists) {
      await ownHiddenRef.delete();
    }

    final channel = channelRef;
    await _deleteQuery(channel.collection('activity'));
    await _deleteQuery(channel.collection('joinRequests'));

    // Reactions are nested under messages and must be deleted before messages.
    // Process messages in bounded pages to avoid loading an entire large chat.
    final messagesQuery = channel.collection('messages');
    while (true) {
      final messages = await messagesQuery.limit(100).get();
      if (messages.docs.isEmpty) break;
      for (final message in messages.docs) {
        await _deleteQuery(message.reference.collection('reactions'));
      }
      await _deleteDocuments(messages.docs.map((doc) => doc.reference));
    }

    // Delete memberships last among child collections so owner checks remain
    // available throughout cleanup. The rules also allow owner retries if a
    // previous attempt stopped after removing some members.
    await _deleteQuery(channel.collection('members'));

    await channelRef.delete();
    await groupRef.delete();
  }
}
