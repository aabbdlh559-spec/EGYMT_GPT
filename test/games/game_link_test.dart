import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/games/platform/game_link.dart';

void main() {
  tearDown(() => GameLink.httpsHosts = const <String>[]);

  test('parses an in-app game link and normalises the code', () {
    final link = GameLink.parse('egymt://game/uno/abc234');
    expect(link, isNotNull);
    expect(link!.gameType, 'uno');
    expect(link.code, 'ABC234');
  });

  test('round-trips through toUri', () {
    const link = GameLink(gameType: 'uno', code: 'ABC234');
    expect(link.toUri().toString(), 'egymt://game/uno/ABC234');
    expect(GameLink.parse(link.toUri().toString()), link);
  });

  test('rejects other hosts, extra segments, bad codes and other schemes', () {
    for (final bad in [
      'egymt://invite/ABC234',
      'egymt://game/uno',
      'egymt://game/uno/ABC234/extra',
      'egymt://game/uno/ABC0DE',
      'egymt://game/UNO!/ABC234',
      'javascript:alert(1)',
      'https://example.com/g/uno/ABC234',
      '',
    ]) {
      expect(GameLink.parse(bad), isNull, reason: bad);
    }
  });

  test('HTTPS links work only for hosts that were explicitly configured', () {
    expect(GameLink.parse('https://play.example.org/g/uno/ABC234'), isNull);
    GameLink.httpsHosts = const ['play.example.org'];
    final link = GameLink.parse('https://play.example.org/g/uno/ABC234');
    expect(link, const GameLink(gameType: 'uno', code: 'ABC234'));
    expect(GameLink.parse('https://evil.example.org/g/uno/ABC234'), isNull);
    expect(link!.toShareText(), 'https://play.example.org/g/uno/ABC234');
  });
}
