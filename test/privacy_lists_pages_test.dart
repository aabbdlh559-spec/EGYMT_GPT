import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/friends/friend_service.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_service.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/discover_groups_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/find_friends_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/friends_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/groups_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/managed_groups_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/single_item_group_widget.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';

import 'helpers/fakes.dart';

Widget _app(Widget home) => MaterialApp(
      locale: Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

GroupEntity _group(String id, String owner, {String mode = 'approval', String category = 'general'}) =>
    GroupEntity(groupId: id, groupName: 'Group $id', uid: owner, joinMode: mode, category: category);

FakeGroupsBackend _groupsBackend() {
  final backend = FakeGroupsBackend();
  backend.addGroup(_group('mine', 'me'));
  backend.addGroup(_group('joined', 'bob'), memberUids: ['me']);
  backend.addGroup(_group('bob-public', 'bob', category: 'fitness'));
  backend.addGroup(_group('bob-private', 'bob', mode: 'inviteOnly'));
  return backend;
}

FakeFriendsBackend _friendsBackend() {
  final backend = FakeFriendsBackend();
  backend.addUser('me', 'Me', publicId: '11111111');
  backend.addUser('ali', 'Ali', publicId: '22222222');
  backend.addUser('sara', 'Sara', publicId: '33333333');
  backend.addUser('ghost', 'Ghost', publicId: '55555555', discoverable: false);
  backend.makeFriends('me', 'ali');
  return backend;
}

void main() {
  group('Main groups page ("My groups")', () {
    testWidgets('shows only the groups I am a member of', (tester) async {
      final service = GroupService(_groupsBackend());
      await tester.pumpWidget(_app(GroupsPage(uid: 'me', service: service)));
      await tester.pumpAndSettle();

      expect(find.text('Group mine'), findsOneWidget);
      expect(find.text('Group joined'), findsOneWidget);
      expect(find.text('Group bob-public'), findsNothing);
      expect(find.text('Group bob-private'), findsNothing);
    });

    testWidgets('a user with no groups sees none of the existing groups', (tester) async {
      final service = GroupService(_groupsBackend());
      await tester.pumpWidget(_app(GroupsPage(uid: 'stranger', service: service)));
      await tester.pumpAndSettle();

      expect(find.textContaining('Group '), findsNothing);
    });

    testWidgets('the search box filters only within my groups', (tester) async {
      final service = GroupService(_groupsBackend());
      await tester.pumpWidget(_app(GroupsPage(uid: 'me', service: service, query: 'public')));
      await tester.pumpAndSettle();

      // "bob-public" matches the text, but I am not a member of it.
      expect(find.text('Group bob-public'), findsNothing);
      expect(find.text('Group mine'), findsNothing);
    });

    testWidgets('discovery is opened from its own page and lists public groups I have not joined',
        (tester) async {
      final service = GroupService(_groupsBackend());
      await tester.pumpWidget(_app(GroupsPage(uid: 'me', service: service)));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Discover groups'));
      await tester.pumpAndSettle();

      expect(find.byType(DiscoverGroupsPage), findsOneWidget);
      expect(find.text('Group bob-public'), findsOneWidget);
      expect(find.text('Group mine'), findsNothing);
      expect(find.text('Group joined'), findsNothing);
      expect(find.text('Group bob-private'), findsNothing);
    });

    testWidgets('"Groups I manage" is a separate page that lists only groups I own', (tester) async {
      final service = GroupService(_groupsBackend());
      await tester.pumpWidget(_app(GroupsPage(uid: 'me', service: service)));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Groups I manage'));
      await tester.pumpAndSettle();

      expect(find.byType(ManagedGroupsPage), findsOneWidget);
      expect(find.text('Group mine'), findsOneWidget);
      expect(find.text('Group joined'), findsNothing);
    });

    testWidgets('leaving a group takes it off my list', (tester) async {
      final backend = _groupsBackend();
      await tester.pumpWidget(_app(GroupsPage(uid: 'me', service: GroupService(backend))));
      await tester.pumpAndSettle();

      final tile = find.ancestor(
        of: find.text('Group joined'),
        matching: find.byType(SingleItemGroupWidget),
      );
      await tester.tap(find.descendant(
          of: tile,
          matching: find.byWidgetPredicate((widget) => widget is PopupMenuButton<String>),
        ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave group'));
      await tester.pumpAndSettle();
      // Confirm in the dialog.
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Leave group')));
      await tester.pumpAndSettle();

      expect(await backend.isMember('joined', 'me'), isFalse);
      expect(find.text('Group joined'), findsNothing);
      expect(find.text('Group mine'), findsOneWidget);
    });
  });

  group('Group discovery page', () {
    testWidgets('searches by name and filters by category', (tester) async {
      final backend = _groupsBackend();
      backend.addGroup(_group('bob-games', 'bob', category: 'games'));
      await tester.pumpWidget(_app(DiscoverGroupsPage(uid: 'me', service: GroupService(backend))));
      await tester.pumpAndSettle();
      expect(find.text('Group bob-public'), findsOneWidget);
      expect(find.text('Group bob-games'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Games'));
      await tester.pumpAndSettle();
      expect(find.text('Group bob-games'), findsOneWidget);
      expect(find.text('Group bob-public'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'bob-pub');
      await tester.pumpAndSettle();
      expect(find.text('Group bob-public'), findsOneWidget);
      expect(find.text('Group bob-games'), findsNothing);
    });
  });

  group('Friends pages', () {
    testWidgets('the friends page lists only my friends, never every user', (tester) async {
      final service = FriendService(_friendsBackend());
      await tester.pumpWidget(_app(Scaffold(body: FriendsPage(uid: 'me', service: service))));
      await tester.pumpAndSettle();

      expect(find.text('Ali'), findsOneWidget);
      expect(find.text('Sara'), findsNothing);
      expect(find.text('Ghost'), findsNothing);
      expect(find.text('Me'), findsNothing);
    });

    testWidgets('a user with no friends sees an empty friends list', (tester) async {
      final service = FriendService(_friendsBackend());
      await tester.pumpWidget(_app(Scaffold(body: FriendsPage(uid: 'sara', service: service))));
      await tester.pumpAndSettle();

      expect(find.text('Ali'), findsNothing);
      expect(find.text('Me'), findsNothing);
    });

    testWidgets('people are found from the separate find-friends page', (tester) async {
      final service = FriendService(_friendsBackend());
      await tester.pumpWidget(_app(FindFriendsPage(uid: 'me', service: service)));
      await tester.pumpAndSettle();
      // Nothing is listed before searching.
      expect(find.text('Sara'), findsNothing);
      expect(find.text('Ali'), findsNothing);

      await tester.enterText(find.byType(TextField), 'sa');
      await tester.pump(Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
    });

    testWidgets('a hidden user is not found by name but is found by exact user ID', (tester) async {
      final service = FriendService(_friendsBackend());
      await tester.pumpWidget(_app(FindFriendsPage(uid: 'me', service: service)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'gh');
      await tester.pump(Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Ghost'), findsNothing);

      await tester.enterText(find.byType(TextField), '55555555');
      await tester.pump(Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Ghost'), findsOneWidget);
    });

    testWidgets('a person becomes a friend only after the request is accepted', (tester) async {
      final backend = _friendsBackend();
      final service = FriendService(backend);
      await tester.pumpWidget(_app(FindFriendsPage(uid: 'me', service: service)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'sara');
      await tester.pump(Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(find.text('Requested'), findsOneWidget);
      expect(backend.friendships.length, 1); // still only Ali
      expect(backend.requests.length, 1);
    });
  });
}
