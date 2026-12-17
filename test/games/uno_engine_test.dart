import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/games/uno/uno_engine.dart';

void main() {
  test('starts with 7 cards per player and one face-up card', () {
    final s = UnoEngine.start([
      const UnoPlayer(uid: 'a', name: 'A'),
      const UnoPlayer(uid: 'b', name: 'B'),
    ], random: Random(1));
    expect(s.hands['a']!.length, 7);
    expect(s.hands['b']!.length, 7);
    expect(s.discardPile.length, 1);
    // 108-card deck minus 14 dealt cards and one face-up card.
    expect(s.drawPile.length, 93);
  });

  test('rejects moves by a player who does not own the turn', () {
    final s = UnoEngine.start([
      const UnoPlayer(uid: 'a', name: 'A'),
      const UnoPlayer(uid: 'b', name: 'B'),
    ], random: Random(2));
    expect(() => UnoEngine.draw(s, 'b'), throwsA(isA<UnoRuleException>()));
  });

  test('drawing adds one card and requires a decision', () {
    final s = UnoEngine.start([
      const UnoPlayer(uid: 'a', name: 'A'),
      const UnoPlayer(uid: 'b', name: 'B'),
    ], random: Random(3));
    final next = UnoEngine.draw(s, 'a');
    expect(next.hands['a']!.length, 8);
    expect(next.awaitingDrawDecision, isTrue);
    expect(() => UnoEngine.draw(next, 'a'), throwsA(isA<UnoRuleException>()));
  });

  test('duplicate player identities are rejected', () {
    expect(() => UnoEngine.start([
      const UnoPlayer(uid: 'a', name: 'A'),
      const UnoPlayer(uid: 'a', name: 'Again'),
    ]), throwsA(isA<UnoRuleException>()));
  });
}
