import 'package:cloud_firestore/cloud_firestore.dart';

/// Who may find and join a room. One model for all three kinds of room.
enum RoomVisibility {
  /// Listed in "open rooms"; any signed-in user may join.
  public,

  /// Never listed; joined only with its (long) code or link.
  private,

  /// Tied to one EGYMT group; only members of that group may join.
  group,
}

enum RoomStatus { waiting, playing, finished, abandoned }

/// Keep in step with `duration.value(2, 'h')` in the games security rules.
const Duration waitingLifetime = Duration(hours: 2);

/// Stored form of an enum value ("public", "waiting", ...).
String enumWire(Object value) => value.toString().split('.').last;

RoomVisibility roomVisibilityFrom(Object? value) {
  for (final v in RoomVisibility.values) {
    if (enumWire(v) == value) return v;
  }
  return RoomVisibility.public;
}

RoomStatus roomStatusFrom(Object? value) {
  for (final v in RoomStatus.values) {
    if (enumWire(v) == value) return v;
  }
  return RoomStatus.waiting;
}

/// The profile fields a room copies from the signed-in user (their EGYMT
/// identity), so everybody sees the same name and picture as in the app.
class GameIdentity {
  final String uid;
  final String name;
  final int? avatarIndex;
  final String profileUrl;
  final String publicId;

  const GameIdentity({
    required this.uid,
    required this.name,
    this.avatarIndex,
    this.profileUrl = '',
    this.publicId = '',
  });
}

class GamePlayer {
  final String uid;
  final String name;
  final int? avatarIndex;
  final String profileUrl;
  final String publicId;

  const GamePlayer({
    required this.uid,
    required this.name,
    this.avatarIndex,
    this.profileUrl = '',
    this.publicId = '',
  });

  factory GamePlayer.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return GamePlayer(
      uid: _str(d['uid'], doc.id),
      name: _str(d['name'], ''),
      avatarIndex: d['avatarIndex'] is int ? d['avatarIndex'] as int : null,
      profileUrl: _str(d['profileUrl'], ''),
      publicId: _str(d['publicId'], ''),
    );
  }
}

class GameRoom {
  /// Document id and the code people type or share.
  final String code;
  final String gameType;
  final RoomVisibility visibility;
  final String? groupId;
  final String hostUid;
  final String hostName;
  final int? hostAvatarIndex;
  final RoomStatus status;
  final int maxPlayers;
  final int playerCount;
  final List<String> playerUids;
  final DateTime? createdAt;
  final String? winnerUid;

  const GameRoom({
    required this.code,
    required this.gameType,
    required this.visibility,
    this.groupId,
    required this.hostUid,
    this.hostName = '',
    this.hostAvatarIndex,
    required this.status,
    required this.maxPlayers,
    required this.playerCount,
    required this.playerUids,
    this.createdAt,
    this.winnerUid,
  });

  factory GameRoom.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    final uids = d['playerUids'] is List
        ? (d['playerUids'] as List).whereType<String>().toList()
        : <String>[];
    return GameRoom(
      code: doc.id,
      gameType: _str(d['gameType'], ''),
      visibility: roomVisibilityFrom(d['visibility']),
      groupId: d['groupId'] is String ? d['groupId'] as String : null,
      hostUid: _str(d['hostUid'], ''),
      hostName: _str(d['hostName'], ''),
      hostAvatarIndex: d['hostAvatarIndex'] is int ? d['hostAvatarIndex'] as int : null,
      status: roomStatusFrom(d['status']),
      maxPlayers: d['maxPlayers'] is int ? d['maxPlayers'] as int : 2,
      playerCount: d['playerCount'] is int ? d['playerCount'] as int : uids.length,
      playerUids: uids,
      createdAt: _time(d['createdAt']),
      winnerUid: d['winnerUid'] is String ? d['winnerUid'] as String : null,
    );
  }

  int get seatsLeft => maxPlayers - playerCount;
  bool get isFull => seatsLeft <= 0;

  /// A room that has not started stops accepting players [waitingLifetime]
  /// after the server created it. The security rules enforce the same limit with
  /// the server clock; this copy only hides stale rooms from the list.
  DateTime? get expiresAt => createdAt?.add(waitingLifetime);

  bool isExpired(DateTime now) {
    final end = expiresAt;
    return status == RoomStatus.waiting && end != null && now.isAfter(end);
  }

  bool hasPlayer(String uid) => playerUids.contains(uid);

  /// Whether a new player may still enter. Group membership is checked
  /// separately by the repository and enforced again by the security rules.
  bool canJoin(String uid, DateTime now) =>
      status == RoomStatus.waiting && !isFull && !isExpired(now) && !hasPlayer(uid);
}

String _str(Object? value, String fallback) => value is String ? value : fallback;

DateTime? _time(Object? value) => value is Timestamp ? value.toDate() : null;
