/// Pure presence rules. No Firebase types, so they can be tested directly.
///
/// Each app launch is one session with its own document. A session is alive while
/// it keeps writing a fresh `seenAt`. A user is online when at least one session
/// is alive. Closing the app deletes that session only, so other devices of the
/// same account are not affected, and there is no shared counter to drift.
class PresenceLogic {
  static const Duration heartbeatInterval = Duration(minutes: 5);

  /// A session older than this is treated as gone (for example the app was killed).
  static const Duration staleAfter = Duration(minutes: 12);

  /// Writes older than this are rejected by the security rules (see firestore.rules.proposed).
  static const Duration writeWindowBehind = Duration(minutes: 10);

  /// Clock skew allowed into the future by the security rules.
  static const Duration writeWindowAhead = Duration(minutes: 2);

  /// True when at least one session wrote a fresh heartbeat.
  static bool isOnline({required List<DateTime> seenAts, required DateTime now}) {
    return seenAts.any((seenAt) {
      final age = now.difference(seenAt);
      return age < staleAfter && age.inMilliseconds >= -writeWindowAhead.inMilliseconds;
    });
  }

  /// Most recent heartbeat across all sessions, or null if there is none.
  static DateTime? lastSeen(List<DateTime> seenAts) {
    if (seenAts.isEmpty) return null;
    return seenAts.reduce((a, b) => a.isAfter(b) ? a : b);
  }

  /// Presence as data. The UI turns it into text in the user's language
  /// (see lib/l10n/l10n_texts.dart), so no English text lives here.
  static PresenceStatus status({required List<DateTime> seenAts, required DateTime now}) {
    if (isOnline(seenAts: seenAts, now: now)) {
      return const PresenceStatus(PresenceKind.online);
    }
    final last = lastSeen(seenAts);
    if (last == null) return const PresenceStatus(PresenceKind.offline);
    return PresenceStatus(dayKind(last, now), last);
  }

  /// Which day a last-seen time falls on, relative to [now].
  static PresenceKind dayKind(DateTime lastSeen, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final seenDay = DateTime(lastSeen.year, lastSeen.month, lastSeen.day);
    final daysAgo = today.difference(seenDay).inDays;
    if (daysAgo == 0) return PresenceKind.lastSeenToday;
    if (daysAgo == 1) return PresenceKind.lastSeenYesterday;
    return PresenceKind.lastSeenOn;
  }
}

enum PresenceKind { online, offline, lastSeenToday, lastSeenYesterday, lastSeenOn }

class PresenceStatus {
  final PresenceKind kind;

  /// Set for the three lastSeen kinds.
  final DateTime? at;

  const PresenceStatus(this.kind, [this.at]);

  bool get isOnline => kind == PresenceKind.online;
}
