import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/games/built_in_games.dart';

void main() {
  test('UNO is registered with a playable table for 2 to 6 players', () {
    expect(builtInGames, hasLength(1));
    final uno = builtInGames.single;
    expect(uno.id, 'uno');
    expect(uno.minPlayers, 2);
    expect(uno.maxPlayers, 6);
    expect(uno.hasTable, isTrue);
  });
}
