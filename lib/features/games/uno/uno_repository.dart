import 'package:supabase_flutter/supabase_flutter.dart';

class UnoRepository {
  UnoRepository([SupabaseClient? client]) : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;

  Stream<Map<String, dynamic>?> watchMatch(String code) => _client
      .from('uno_matches').stream(primaryKey: ['room_code'])
      .map((rows) { final matches = rows.where((r) => r['room_code'] == code).toList(); return matches.isEmpty ? null : Map<String, dynamic>.from(matches.first); });

  Stream<List<Map<String, dynamic>>> watchOwnHand(String code, String uid) => _client
      .from('uno_player_hands').stream(primaryKey: ['room_code', 'player_uid'])
      .map((rows) => rows.where((r) => r['room_code'] == code && r['player_uid'] == uid)
          .map((r) => Map<String, dynamic>.from(r)).toList());

  Stream<List<Map<String, dynamic>>> watchPlayers(String code) => _client
      .from('game_room_players').stream(primaryKey: ['room_code', 'player_uid'])
      .map((rows) => rows.where((r) => r['room_code'] == code)
          .map((r) => Map<String, dynamic>.from(r)).toList());

  Stream<Map<String, dynamic>?> watchRoom(String code) => _client
      .from('game_rooms').stream(primaryKey: ['room_code'])
      .map((rows) { final matches = rows.where((r) => r['room_code'] == code).toList(); return matches.isEmpty ? null : Map<String, dynamic>.from(matches.first); });

  Future<void> start(String code) async => _action(code, 'start');
  Future<Map<String, dynamic>> draw(String code) => _action(code, 'draw');
  Future<Map<String, dynamic>> pass(String code) => _action(code, 'pass');
  Future<Map<String, dynamic>> play(String code, String cardId, {String? color}) =>
      _action(code, 'play', cardId: cardId, color: color);

  Future<Map<String, dynamic>> _action(String code, String action,
      {String? cardId, String? color}) async {
    final result = await _client.rpc('egymt_uno_action', params: {
      'p_room_code': code, 'p_action': action,
      'p_card_id': cardId, 'p_chosen_color': color,
    });
    return result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{'ok': true};
  }
}