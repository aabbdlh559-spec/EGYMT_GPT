import 'package:flutter_test/flutter_test.dart';

import 'package:self_host_group_chat_app/features/data/presence/presence_logic.dart';

void main() {
  final now = DateTime(2026, 11, 23, 10, 0);

  test('a fresh session is online', () {
    expect(
      PresenceLogic.isOnline(seenAts: [now.subtract(Duration(minutes: 3))], now: now),
      isTrue,
    );
  });

  test('a timestamp far beyond the allowed clock skew is not online', () {
    expect(
      PresenceLogic.isOnline(
        seenAts: [now.add(Duration(minutes: 3))],
        now: now,
      ),
      isFalse,
    );
  });

  test('no sessions is offline', () {
    expect(PresenceLogic.isOnline(seenAts: [], now: now), isFalse);
  });

  test('a killed app leaves a session that expires', () {
    expect(
      PresenceLogic.isOnline(seenAts: [now.subtract(Duration(minutes: 13))], now: now),
      isFalse,
    );
  });

  test('one live device keeps the account online while another session is stale', () {
    expect(
      PresenceLogic.isOnline(
        seenAts: [
          now.subtract(Duration(hours: 2)), // killed app, never closed
          now.subtract(Duration(minutes: 2)), // still open on another device
        ],
        now: now,
      ),
      isTrue,
    );
  });

  test('closing one device does not hide the account when another is open', () {
    // The closed device deleted its own session; only the open device remains.
    expect(
      PresenceLogic.isOnline(seenAts: [now.subtract(Duration(minutes: 4))], now: now),
      isTrue,
    );
  });

  test('last seen is the most recent heartbeat across sessions', () {
    final older = now.subtract(Duration(hours: 3));
    final newer = now.subtract(Duration(hours: 1));
    expect(PresenceLogic.lastSeen([older, newer]), newer);
    expect(PresenceLogic.lastSeen([]), isNull);
  });

  test('status is online only when a session is alive', () {
    expect(PresenceLogic.status(seenAts: [now], now: now).kind, PresenceKind.online);
    expect(PresenceLogic.status(seenAts: [], now: now).kind, PresenceKind.offline);
    expect(PresenceLogic.status(seenAts: [], now: now).at, isNull);
  });

  test('last seen is classified as today, yesterday or an older date', () {
    final earlierToday = DateTime(2026, 11, 23, 9, 5);
    final yesterday = DateTime(2026, 11, 22, 18, 30);
    final older = DateTime(2026, 11, 10, 8, 0);

    expect(PresenceLogic.status(seenAts: [earlierToday.subtract(Duration(hours: 0))], now: now.add(Duration(hours: 2))).kind,
        PresenceKind.lastSeenToday);
    expect(PresenceLogic.dayKind(earlierToday, now), PresenceKind.lastSeenToday);
    expect(PresenceLogic.dayKind(yesterday, now), PresenceKind.lastSeenYesterday);
    expect(PresenceLogic.dayKind(older, now), PresenceKind.lastSeenOn);
    expect(PresenceLogic.status(seenAts: [older], now: now).at, older);
  });
}
