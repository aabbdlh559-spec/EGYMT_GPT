import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/games/platform/room_code.dart';

void main() {
  test('public codes are 6 characters from the safe alphabet', () {
    final rng = Random(7);
    for (var i = 0; i < 200; i++) {
      final code = RoomCode.generate(private: false, random: rng);
      expect(code.length, RoomCode.publicLength);
      expect(RoomCode.isValid(code), isTrue, reason: code);
      for (final ch in code.split('')) {
        expect(RoomCode.alphabet.contains(ch), isTrue, reason: code);
      }
    }
  });

  test('private codes are the long form', () {
    final code = RoomCode.generate(private: true, random: Random(3));
    expect(code.length, RoomCode.privateLength);
    expect(RoomCode.isPrivateLength(code), isTrue);
    expect(RoomCode.isPrivateLength('ABC234'), isFalse);
  });

  test('look-alike characters, symbols and wrong lengths are rejected', () {
    for (final bad in ['ABC0DE', 'ABCIDE', 'ABC1DE', 'ABCODE', 'ABC23', 'ABCDEFGHJKL', 'ab c23', 'AB!234']) {
      expect(RoomCode.isValid(bad), isFalse, reason: bad);
    }
    expect(RoomCode.isValid('ABC234'), isTrue);
    expect(RoomCode.isValid('ABCDEFGH23'), isTrue);
  });

  test('normalize trims and upper-cases what people type', () {
    expect(RoomCode.normalize('  abc234 '), 'ABC234');
  });
}
