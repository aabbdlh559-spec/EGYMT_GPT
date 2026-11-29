import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/friends/friend_service.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_logic.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

import 'helpers/fakes.dart';

List<String> _names(List<UserEntity> users) => users.map((u) => u.name).toList();

void main() {
  late FakeFriendsBackend backend;
  late FriendService service;

  setUp(() {
    backend = FakeFriendsBackend();
    service = FriendService(backend);
    backend.addUser('me', 'Me', publicId: '11111111');
    backend.addUser('ali', 'Ali', publicId: '22222222');
    backend.addUser('sara', 'Sara', publicId: '33333333');
    backend.addUser('omar', 'Omar', publicId: '44444444');
    backend.addUser('ghost', 'Ghost', publicId: '55555555', discoverable: false);
    backend.makeFriends('me', 'ali');
  });

  group('My friends', () {
    test('lists only accepted friends, not every user of the app', () async {
      expect(_names(await service.watchFriends('me').first), ['Ali']);
    });

    test('does not include me, pending senders, or people I sent a request to', () async {
      await service.sendRequest('me', 'sara');
      await service.sendRequest('omar', 'me');
      expect(_names(await service.watchFriends('me').first), ['Ali']);
    });

    test('a user without friends sees an empty list', () async {
      expect(await service.watchFriends('omar').first, isEmpty);
    });

    test('friendship is mutual only after acceptance', () async {
      await service.sendRequest('sara', 'me');
      expect(_names(await service.watchFriends('sara').first), isEmpty);
      expect(_names(await service.watchFriends('me').first), ['Ali']);
      await service.acceptRequest('me', 'sara');
      expect(_names(await service.watchFriends('me').first), ['Ali', 'Sara']);
      expect(_names(await service.watchFriends('sara').first), ['Me']);
      expect(await service.watchIncomingCount('me').first, 0);
    });

    test('declining or cancelling never creates a friendship', () async {
      await service.sendRequest('sara', 'me');
      await service.declineRequest('me', 'sara');
      await service.sendRequest('me', 'omar');
      await service.cancelRequest('me', 'omar');
      expect(_names(await service.watchFriends('me').first), ['Ali']);
      expect(await service.watchIncomingCount('me').first, 0);
    });

    test('removing a friend removes them for both sides', () async {
      await service.removeFriend('me', 'ali');
      expect(await service.watchFriends('me').first, isEmpty);
      expect(await service.watchFriends('ali').first, isEmpty);
    });

    test('cannot send a request to myself', () {
      expect(() => service.sendRequest('me', 'me'), throwsArgumentError);
    });

    test('incoming senders are listed from pending requests only', () async {
      await service.sendRequest('sara', 'me');
      expect(_names(await service.watchIncomingSenders('me').first), ['Sara']);
    });
  });

  group('Find friends (discovery)', () {
    test('finds people by name from the public directory', () async {
      expect(_names(await service.search('me', 'sa')), ['Sara']);
      expect(_names(await service.search('me', 'O')), ['Omar']);
    });

    test('never returns me', () async {
      expect(await service.search('me', 'me'), isEmpty);
      expect(await service.search('me', '11111111'), isEmpty);
    });

    test('finds a person by their exact user id', () async {
      expect(_names(await service.search('me', '33333333')), ['Sara']);
    });

    test('finds IDs pasted with separators or Arabic digits', () async {
      expect(_names(await service.search('me', '33-333-333')), ['Sara']);
      expect(_names(await service.search('me', '٣٣٣٣٣٣٣٣')), ['Sara']);
    });

    test('hidden users are not found by name or browsing', () async {
      expect(await service.search('me', 'Gh'), isEmpty);
    });

    test('hidden users can still be found by exact user id (unchanged behaviour)', () async {
      expect(_names(await service.search('me', '55555555')), ['Ghost']);
    });

    test('empty input returns nothing instead of everybody', () async {
      expect(await service.search('me', ''), isEmpty);
      expect(await service.search('me', '   '), isEmpty);
    });

    test('relations tell the page which button to show', () async {
      await service.sendRequest('me', 'sara');
      await service.sendRequest('omar', 'me');
      final relations = await service.watchRelations('me').first;
      expect(relations.of('ali'), FriendRelation.friend);
      expect(relations.of('sara'), FriendRelation.requestSent);
      expect(relations.of('omar'), FriendRelation.requestReceived);
      expect(relations.of('ghost'), FriendRelation.none);
      expect(relations.of('me'), FriendRelation.self);
    });
  });

  test('friend and request ids do not depend on the order of the two users', () {
    expect(friendshipId('a', 'b'), friendshipId('b', 'a'));
    expect(friendRequestId('a', 'b'), isNot(friendRequestId('b', 'a')));
  });
}
