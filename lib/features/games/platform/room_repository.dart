import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseFirestore;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'game_room.dart';
import 'room_code.dart';

enum RoomError { notFound, full, alreadyStarted, expired, notAllowed, invalidCode, failed }

class RoomException implements Exception {
  final RoomError error;
  const RoomException(this.error);
  @override
  String toString() => 'RoomException($error)';
}

abstract class RoomRepository {
  Future<String> createRoom({
    required String gameType,
    required RoomVisibility visibility,
    required int maxPlayers,
    required GameIdentity me,
    String? groupId,
  });
  Future<GameRoom> joinRoom({required String code, required GameIdentity me});
  Future<void> leaveRoom({required String code, required String uid});
  Future<String> quickPlay({
    required String gameType,
    required int maxPlayers,
    required GameIdentity me,
  });
  Stream<GameRoom?> watchRoom(String code);
  Stream<List<GamePlayer>> watchPlayers(String code);
  Stream<List<GameRoom>> watchOpenRooms(String gameType);
}

/// Kept under the old class name so existing game UI constructors remain
/// source-compatible. All room persistence now goes to Supabase.
class FirestoreRoomRepository implements RoomRepository {
  FirestoreRoomRepository(FirebaseFirestore _) : _client = Supabase.instance.client;
  final SupabaseClient _client;

  Map<String, dynamic> _roomRow(Map<String, dynamic> d) => d;

  GameRoom _room(Map<String, dynamic> d) {
    final uids = d['player_uids'] is List
        ? (d['player_uids'] as List).whereType<String>().toList()
        : <String>[];
    final created = d['created_at'];
    return GameRoom(
      code: (d['room_code'] ?? '').toString(),
      gameType: (d['game_type'] ?? '').toString(),
      visibility: roomVisibilityFrom(d['visibility']),
      groupId: d['group_id'] as String?,
      hostUid: (d['host_uid'] ?? '').toString(),
      hostName: (d['host_name'] ?? '').toString(),
      hostAvatarIndex: d['host_avatar_index'] as int?,
      status: roomStatusFrom(d['status']),
      maxPlayers: (d['max_players'] as num?)?.toInt() ?? 2,
      playerCount: (d['player_count'] as num?)?.toInt() ?? uids.length,
      playerUids: uids,
      createdAt: created is DateTime ? created : (created is String ? DateTime.tryParse(created) : null),
      winnerUid: d['winner_uid'] as String?,
    );
  }

  GamePlayer _player(Map<String, dynamic> d) => GamePlayer(
    uid: (d['player_uid'] ?? '').toString(),
    name: (d['display_name'] ?? '').toString(),
    avatarIndex: d['avatar_index'] as int?,
    profileUrl: (d['profile_url'] ?? '').toString(),
    publicId: (d['public_id'] ?? '').toString(),
  );

  RoomException _mapError(Object error) {
    if (error is PostgrestException) {
      final message = '${error.message} ${error.code ?? ''}'.toLowerCase();
      if (message.contains('not_found') || error.code == 'P0002') return const RoomException(RoomError.notFound);
      if (message.contains('full')) return const RoomException(RoomError.full);
      if (message.contains('already_started')) return const RoomException(RoomError.alreadyStarted);
      if (message.contains('expired')) return const RoomException(RoomError.expired);
      if (message.contains('invalid_code') || message.contains('invalid_room')) return const RoomException(RoomError.invalidCode);
      if (message.contains('not_allowed') || error.code == '42501') return const RoomException(RoomError.notAllowed);
      if (message.contains('room_code_taken')) return const RoomException(RoomError.failed);
    }
    return const RoomException(RoomError.failed);
  }

  @override
  Future<String> createRoom({
    required String gameType,
    required RoomVisibility visibility,
    required int maxPlayers,
    required GameIdentity me,
    String? groupId,
  }) async {
    // Group rooms stay disabled until the server validates membership in Firestore.
    if (visibility == RoomVisibility.group || groupId != null) {
      throw const RoomException(RoomError.notAllowed);
    }
    final code = RoomCode.generate(private: visibility == RoomVisibility.private);
    try {
      await _client.rpc('egymt_create_game_room', params: {
        'p_room_code': code,
        'p_game_type': gameType,
        'p_visibility': enumWire(visibility),
        'p_max_players': maxPlayers,
        'p_host_name': me.name,
        'p_host_avatar_index': me.avatarIndex,
        'p_profile_url': me.profileUrl,
        'p_public_id': me.publicId,
      });
      return code;
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<GameRoom> joinRoom({required String code, required GameIdentity me}) async {
    final normalized = RoomCode.normalize(code);
    if (!RoomCode.isValid(normalized)) throw const RoomException(RoomError.invalidCode);
    try {
      final result = await _client.rpc('egymt_join_game_room', params: {
        'p_room_code': normalized,
        'p_display_name': me.name,
        'p_avatar_index': me.avatarIndex,
        'p_profile_url': me.profileUrl,
        'p_public_id': me.publicId,
      });
      if (result is Map) return _room(Map<String, dynamic>.from(result));
      throw const RoomException(RoomError.failed);
    } catch (e) {
      if (e is RoomException) rethrow;
      throw _mapError(e);
    }
  }

  @override
  Future<void> leaveRoom({required String code, required String uid}) async {
    final currentUid = Supabase.instance.client.auth.currentUser?.id;
    // Firebase third-party tokens are not represented as a Supabase Auth user;
    // the signed Firebase subject is checked by the SQL function itself.
    if (currentUid != null && currentUid != uid) {
      throw const RoomException(RoomError.notAllowed);
    }
    try {
      await _client.rpc('egymt_leave_game_room', params: {'p_room_code': code});
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<String> quickPlay({
    required String gameType,
    required int maxPlayers,
    required GameIdentity me,
  }) async {
    try {
      final rows = await _client.from('game_rooms')
          .select()
          .eq('game_type', gameType)
          .eq('visibility', 'public')
          .eq('status', 'waiting')
          .order('created_at', ascending: false)
          .limit(15);
      for (final row in rows) {
        final room = _room(_roomRow(Map<String, dynamic>.from(row)));
        if (!room.canJoin(me.uid, DateTime.now())) continue;
        try {
          await joinRoom(code: room.code, me: me);
          return room.code;
        } on RoomException {
          continue;
        }
      }
    } catch (_) {
      // If listing fails, create a new room instead.
    }
    return createRoom(
      gameType: gameType,
      visibility: RoomVisibility.public,
      maxPlayers: maxPlayers,
      me: me,
    );
  }

  @override
  Stream<GameRoom?> watchRoom(String code) {
    return _client.from('game_rooms')
        .stream(primaryKey: ['room_code'])
        .map((rows) {
          final matches = rows.where((row) => row['room_code'] == code);
          return matches.isEmpty ? null : _room(matches.first);
        });
  }

  @override
  Stream<List<GamePlayer>> watchPlayers(String code) {
    return _client.from('game_room_players')
        .stream(primaryKey: ['room_code', 'player_uid'])
        .map((rows) => rows
            .where((row) => row['room_code'] == code)
            .map(_player)
            .toList());
  }

  @override
  Stream<List<GameRoom>> watchOpenRooms(String gameType) {
    return _client.from('game_rooms')
        .stream(primaryKey: ['room_code'])
        .map((rows) {
          final now = DateTime.now();
          return rows
              .where((row) =>
                  row['game_type'] == gameType &&
                  row['visibility'] == 'public' &&
                  row['status'] == 'waiting')
              .map(_room)
              .where((room) => !room.isFull && !room.isExpired(now))
              .toList()
            ..sort((a, b) => (b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)));
        });
  }
}
