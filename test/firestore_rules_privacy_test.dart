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

      test('only the owner can delete a group in active rules', () {
        final block = _block(rules, '/groups/{groupId}');
        if (file == 'firestore.rules') {
          expect(block, contains('allow delete: if isGroupOwner(groupId)'));
        } else {
          expect(block, contains('allow delete: if false'));
        }
      });

      test('chat message rules accept only the supported text and media types', () {
        expect(rules, contains("type in ['TEXT', 'IMAGE', 'AUDIO']"));
        expect(rules, isNot(contains("request.resource.data.type == 'TEXT'")));
      });

      test('private group metadata stays hidden from non-members', () {
        final block = _block(rules, '/groups/{groupId}');
        if (file == 'firestore.rules') {
          expect(block, contains("resource.data.get('joinMode', null) == 'approval'"));
          expect(block, contains('isGroupMember(groupId)'));
          expect(block, contains('isGroupOwner(groupId)'));
        } else {
          expect(block, contains("resource.data.joinMode == 'approval'"));
          expect(block, contains('isGroupMember(groupId)'));
        }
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

  test('active rules accept legacy groups without missing-field failures', () {
    final rules = File('firestore.rules').readAsStringSync();
    expect(rules, contains('function canRequestToJoin(groupId)'));
    expect(rules, contains("group.get('disabled', false)"));
    expect(rules, contains("group.get('joinMode', null)"));
    final requests = _block(rules, '/joinRequests/{requesterId}');
    expect(requests, contains('canRequestToJoin(groupId)'));
  });

  test('active rules let only the owner clean group descendants and parents', () {
    final rules = File('firestore.rules').readAsStringSync();
    expect(_block(rules, '/groups/{groupId}'), contains('allow delete: if isGroupOwner(groupId)'));
    expect(_block(rules, '/groupChatChannel/{groupId}'), contains('allow delete: if isGroupOwner(groupId)'));
    expect(_block(rules, '/members/{memberId}'), contains('allow delete: if isGroupOwner(groupId)'));
    expect(_block(rules, '/activity/{activityId}'), contains('allow delete: if isGroupModerator(groupId) || isGroupOwner(groupId)'));
    expect(_block(rules, '/joinRequests/{requesterId}'), contains('isGroupOwner(groupId)'));
    expect(_block(rules, '/messages/{messageId}'), contains('allow read: if isGroupOwner(groupId)'));
    expect(_block(rules, '/groupInvites/{code}'), contains('allow delete: if isGroupOwner(resource.data.groupId)'));
    expect(rules, contains('function groupIsDeleting(groupId)'));
    expect(_block(rules, '/messages/{messageId}'), contains('!groupIsDeleting(groupId)'));
    expect(_block(rules, '/joinRequests/{requesterId}'), contains('!groupIsDeleting(groupId)'));
    expect(_block(rules, '/hiddenGroups/{groupId}'), contains('allow delete: if signedIn() && request.auth.uid == userId'));
  });

  test('app deletion is paginated, owner checked, and removes parents last', () {
    final source = File('lib/features/data/groups/firestore_groups_backend.dart').readAsStringSync();
    expect(source, contains('FirebaseAuth.instance.currentUser?.uid'));
    expect(source, contains("groupSnapshot.data()?['deleting'] != true"));
    expect(source, contains("groupRef.update({'deleting': true})"));
    expect(source, contains('query.limit(400).get()'));
    expect(source, contains('messagesQuery.limit(100).get()'));
    expect(source, contains('_hidden(uid).doc(groupId)'));
    expect(source, isNot(contains("httpsCallable('deleteGroup')")));
    expect(source.indexOf('await channelRef.delete()'), lessThan(source.indexOf('await groupRef.delete()')));
  });

  test('owned approval-group query has its composite Firestore index', () {
    final indexes = File('firestore.indexes.json').readAsStringSync();
    expect(indexes, contains('"collectionGroup": "groups"'));
    expect(indexes, contains('"fieldPath": "uid"'));
    expect(indexes, contains('"fieldPath": "joinMode"'));
    final firebase = File('firebase.json').readAsStringSync();
    expect(firebase, contains('"indexes": "firestore.indexes.json"'));
  });

  test('trusted group operation functions remain available as optional fallbacks', () {
    final functions = File('functions/index.js').readAsStringSync();
    expect(functions, contains('exports.deleteGroup'));
    expect(functions, contains('exports.transferOwnership'));
  });
}
