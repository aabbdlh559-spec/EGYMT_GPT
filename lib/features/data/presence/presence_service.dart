import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_logic.dart';

/// All live heartbeats of one user (one entry per session).
class PresenceData {
  final List<DateTime> seenAts;

  const PresenceData({required this.seenAts});

  bool isOnlineAt(DateTime now) => PresenceLogic.isOnline(seenAts: seenAts, now: now);

  PresenceStatus statusAt(DateTime now) => PresenceLogic.status(seenAts: seenAts, now: now);
}

/// Writes this app launch's session under `presence/{uid}/sessions/{sessionId}`.
///
/// - Created on start and on resume, refreshed every heartbeat interval.
/// - Deleted on pause, detach and stop. Only this session is removed.
/// - Writes that wait offline are rejected by the server if they are older than the
///   rule window, so a queued heartbeat cannot make the user look online later.
/// - Sessions left behind by a killed app are removed on the next start.
class PresenceTracker with WidgetsBindingObserver {
  static const String collection = 'presence';
  static const String sessionsCollection = 'sessions';

  final String uid;
  final String sessionId;
  final FirebaseFirestore _firestore;

  bool _started = false;
  bool _open = false;
  Timer? _heartbeat;

  PresenceTracker({required this.uid, FirebaseFirestore? firestore})
      : sessionId = _newSessionId(),
        _firestore = firestore ?? FirebaseFirestore.instance;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _openSession();
    _removeOldSessions();
  }

  void stop() {
    if (!_started) return;
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    _close();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Flutter 3.7 has only these four states. 'hidden' does not exist here.
    switch (state) {
      case AppLifecycleState.resumed:
        if (_started) _openSession();
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _close();
        break;
      case AppLifecycleState.inactive:
        // Transient (for example a notification shade). Nothing changes.
        break;
    }
  }

  DocumentReference<Map<String, dynamic>> get _sessionRef => _firestore
      .collection(collection)
      .doc(uid)
      .collection(sessionsCollection)
      .doc(sessionId);

  /// Idempotent: a second resume or start does nothing while the session is open.
  void _openSession() {
    if (_open) return;
    _open = true;
    _beat();
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(PresenceLogic.heartbeatInterval, (_) {
      if (_open) _beat();
    });
  }

  void _close() {
    if (!_open) return;
    _open = false;
    _heartbeat?.cancel();
    _heartbeat = null;
    _sessionRef.delete().catchError((Object error) {
      print("Presence delete failed: $error");
    });
  }

  /// Writes the device time, which the rules check against server time.
  void _beat() {
    _sessionRef
        .set({'seenAt': Timestamp.now()}, SetOptions(merge: true))
        .catchError((Object error) {
      print("Presence write failed: $error");
    });
  }

  /// Deletes this user's sessions older than a day. Those belong to killed apps.
  void _removeOldSessions() {
    final cutoff = Timestamp.fromDate(DateTime.now().subtract(Duration(days: 1)));
    _firestore
        .collection(collection)
        .doc(uid)
        .collection(sessionsCollection)
        .where('seenAt', isLessThan: cutoff)
        .get()
        .then((snapshot) {
      for (final doc in snapshot.docs) {
        doc.reference.delete().catchError((Object error) {
          print("Old presence delete failed: $error");
        });
      }
    }).catchError((Object error) {
      print("Old presence cleanup failed: $error");
    });
  }

  static String _newSessionId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return List.generate(20, (_) => chars[random.nextInt(chars.length)]).join();
  }
}

/// Reads presence. Read-only.
class PresenceRepository {
  final FirebaseFirestore _firestore;

  PresenceRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  /// Live sessions of one user. Empty when the user has none.
  Stream<PresenceData> watch(String uid) {
    final source = _firestore
        .collection(PresenceTracker.collection)
        .doc(uid)
        .collection(PresenceTracker.sessionsCollection)
        .snapshots()
        .map((snapshot) => PresenceData(
              seenAts: snapshot.docs.map(_seenAtOf).whereType<DateTime>().toList(),
            ));
    return _refreshWithClock(source);
  }

  /// Sessions of every user, keyed by uid. Uses a collection group query.
  Stream<Map<String, PresenceData>> watchAll() {
    final source = _firestore
        .collectionGroup(PresenceTracker.sessionsCollection)
        .snapshots()
        .map((snapshot) {
      final byUid = <String, List<DateTime>>{};
      for (final doc in snapshot.docs) {
        final owner = doc.reference.parent.parent?.id;
        final seenAt = _seenAtOf(doc);
        if (owner == null || seenAt == null) continue;
        byUid.putIfAbsent(owner, () => <DateTime>[]).add(seenAt);
      }
      return byUid.map((uid, seenAts) => MapEntry(uid, PresenceData(seenAts: seenAts)));
    });
    return _refreshWithClock(source);
  }

  /// Presence can expire without a Firestore write (for example, when an app
  /// is force-stopped). Re-emit the cached snapshot periodically so widgets
  /// recalculate online/offline state as time passes, without extra reads.
  Stream<T> _refreshWithClock<T>(Stream<T> source) {
    final controller = StreamController<T>();
    T? latest;
    var hasLatest = false;
    Timer? refreshTimer;

    final subscription = source.listen(
      (value) {
        latest = value;
        hasLatest = true;
        if (!controller.isClosed) controller.add(value);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      },
      onDone: () {
        refreshTimer?.cancel();
        if (!controller.isClosed) controller.close();
      },
    );

    refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (hasLatest && !controller.isClosed) controller.add(latest as T);
    });

    controller.onCancel = () async {
      refreshTimer?.cancel();
      await subscription.cancel();
    };
    return controller.stream;
  }

  /// Pending local writes have no server time yet. Their device time is used
  /// instead, and that time is the one the rules will check.
  static DateTime? _seenAtOf(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>?;
    final raw = data?['seenAt'];
    if (raw is Timestamp) return raw.toDate();
    return null;
  }
}
