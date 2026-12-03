import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/games/platform/game_room.dart';

GameRoom room({
  RoomStatus status = RoomStatus.waiting,
  int max = 4,
  List<String> uids = const ['host'],
  DateTime? createdAt,
}) {
  return GameRoom(
    code: 'ABC234',
    gameType: 'uno',
    visibility: RoomVisibility.public,
    hostUid: 'host',
    status: status,
    maxPlayers: max,
    playerCount: uids.length,
    playerUids: uids,
    createdAt: createdAt,
  );
}

void main() {
  final now = DateTime(2026, 12, 3, 12);

  test('a waiting room with free seats can be joined', () {
    expect(room().canJoin('bob', now), isTrue);
  });

  test('cannot join twice, when full, or after the match started', () {
    expect(room().canJoin('host', now), isFalse);
    expect(room(max: 2, uids: ['host', 'a']).canJoin('bob', now), isFalse);
    expect(room(status: RoomStatus.playing).canJoin('bob', now), isFalse);
    expect(room(status: RoomStatus.finished).canJoin('bob', now), isFalse);
    expect(room(status: RoomStatus.abandoned).canJoin('bob', now), isFalse);
  });

  test('a waiting room expires after its lifetime, a running one does not', () {
    final old = now.subtract(waitingLifetime + const Duration(minutes: 1));
    expect(room(createdAt: old).isExpired(now), isTrue);
    expect(room(createdAt: old).canJoin('bob', now), isFalse);
    expect(room(createdAt: now.subtract(const Duration(minutes: 5))).isExpired(now), isFalse);
    expect(room(status: RoomStatus.playing, createdAt: old).isExpired(now), isFalse);
    // Server time not known yet (pending write): never treated as expired.
    expect(room().isExpired(now), isFalse);
  });

  test('seat counting', () {
    final r = room(max: 4, uids: ['host', 'a']);
    expect(r.seatsLeft, 2);
    expect(r.isFull, isFalse);
  });

  test('enum wire names match the values the security rules check', () {
    expect(enumWire(RoomVisibility.group), 'group');
    expect(enumWire(RoomStatus.abandoned), 'abandoned');
    expect(roomVisibilityFrom('private'), RoomVisibility.private);
    expect(roomStatusFrom('nonsense'), RoomStatus.waiting);
  });
}
