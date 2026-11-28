import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_logic.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/user_model.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

/// Reads the signed-in user's own profile and keeps `userDirectory/{uid}` in step
/// with it.
///
/// A user who allows discovery has a directory entry; a user who hid themselves
/// has none. Name search reads only this collection, so hidden users cannot be
/// browsed. Exact ID lookups still use `users` (see FriendsBackend).
class UserDirectoryService {
  final FirebaseFirestore db;

  UserDirectoryService(this.db);

  /// Live profile of one user (the signed-in user's own profile in this app).
  Stream<UserEntity?> watchUser(String uid) {
    return db.collection('users').doc(uid).snapshots().map<UserEntity?>(
          (doc) => doc.exists ? UserModel.fromSnapshot(doc) : null,
        );
  }

  /// Publishes the user's own entry, or removes it when they must not be listed.
  Future<void> publish(UserEntity me) async {
    final directoryRef = db.collection('userDirectory').doc(me.uid);
    final entry = UserDirectoryEntry.forUser(me);
    if (entry == null) {
      await directoryRef.delete();
      return;
    }
    await directoryRef.set({...entry, 'updatedAt': FieldValue.serverTimestamp()});
  }

  /// Keeps the signed-in user's directory entry in step with their profile for as
  /// long as the returned subscription is open. The directory is written only
  /// when the published entry would actually change (see
  /// [UserDirectoryEntry.signature]); a failed write is retried on the next change.
  StreamSubscription<UserEntity?> startSync(String uid) {
    String? lastSignature;
    return watchUser(uid).listen(
      (user) async {
        if (user == null) return;
        final signature = UserDirectoryEntry.signature(user);
        if (signature == lastSignature) return;
        lastSignature = signature;
        try {
          await publish(user);
        } catch (_) {
          lastSignature = null;
        }
      },
      onError: (Object error) {},
    );
  }

  /// Turns "appear in user discovery" on or off for the signed-in user. The
  /// directory entry follows from the profile change (see UserCubit).
  Future<void> setDiscoverable(String uid, bool value) {
    return db.collection('users').doc(uid).update({'discoverable': value});
  }
}
