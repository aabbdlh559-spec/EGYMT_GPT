import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Text-level checks of the rules files. They cannot replace the Firestore
/// emulator, but they stop a privacy rule from being removed or loosened by
/// accident: the lists in the app are only as private as these rules.
String _block(String rules, String path) {
  final start = rules.indexOf('match $path');
  expect(start, greaterThanOrEqualTo(0), reason: 'missing rules for $path');
  final lineEnd = rules.indexOf('\n', start);
  final open = rules.lastIndexOf('{', lineEnd < 0 ? rules.length : lineEnd);
  var depth = 0;
  for (var i = open; i < rules.length; i++) {
    if (rules[i] == '{') depth++;
    if (rules[i] == '}') {
      depth--;
      if (depth == 0) return rules.substring(start, i + 1);
    }
  }
  fail('unbalanced braces in $path');
}

void main() {
  for (final file in ['firestore.rules', 'firestore.rules.proposed']) {
    group(file, () {
      final rules = File(file).readAsStringSync();

      test('braces and parentheses are balanced', () {
        for (final pair in ['{}', '()', '[]']) {
          expect(pair[0].allMatches(rules).length, pair[1].allMatches(rules).length, reason: pair);
        }
      });

      test('friend requests are visible only to the two people involved', () {
        final block = _block(rules, '/friendRequests/{requestId}');
        expect(block, contains('resource.data.fromUid == request.auth.uid'));
        expect(block, contains('resource.data.toUid == request.auth.uid'));
        expect(block, contains('request.resource.data.fromUid == request.auth.uid'));
        expect(block, contains('allow update: if false'));
      });

      test('a friendship is readable only by its members and needs a request from the other side', () {
        final block = _block(rules, '/friendships/{pairId}');
        expect(block, contains('request.auth.uid in resource.data.members'));
        expect(block, contains('friendRequests'));
        expect(block, contains('allow update: if false'));
      });

      test('the user directory can be written only by its own user', () {
        final block = _block(rules, '/userDirectory/{userId}');
        expect(block, contains('request.auth.uid == userId'));
        expect(block, contains('hasOnly'));
        expect(block, isNot(contains('email')));
        expect(block, isNot(contains('phone')));
      });

      test('membership collection-group query is restricted to the signed-in uid', () {
        final block = _block(rules, '/members/{memberId}');
        expect(block, contains('resource.data.uid == request.auth.uid'));
      });

      test('groups cannot be deleted from the client', () {
        final block = _block(rules, '/groups/{groupId}');
        expect(block, contains('allow delete: if false'));
      });

      test('chat message rules accept only the supported text and media types', () {
        expect(rules, contains("type in ['TEXT', 'IMAGE', 'AUDIO']"));
        expect(rules, isNot(contains("request.resource.data.type == 'TEXT'")));
      });

      test('private chat writes respect blocks from either participant', () {
        final direct = _block(rules, '/directChats/{chatId}');
        expect(direct, contains('function blockedEitherWay()'));
        expect(direct, contains(r'users/$(request.auth.uid)/blocked/$(otherUid)'));
        expect(direct, contains(r'users/$(otherUid)/blocked/$(request.auth.uid)'));
        expect(direct, contains('allow create: if isMember()'));
        expect(direct, contains('&& !blockedEitherWay()'));
      });

      test('private groups are readable only by their members', () {
        final block = _block(rules, '/groups/{groupId}');
        expect(block, contains("resource.data.joinMode == 'approval'"));
        expect(block, contains('isGroupMember(groupId)'));
      });

      test('everything not listed stays denied', () {
        expect(rules.trimRight(), endsWith('''match /{document=**} {
      allow read, write: if false;
    }
  }
}'''));
      });
    });
  }

  test('the Cloud Functions needed by leave/transfer/delete exist', () {
    final functions = File('functions/index.js').readAsStringSync();
    expect(functions, contains('exports.deleteGroup'));
    expect(functions, contains('exports.transferOwnership'));
  });
}
