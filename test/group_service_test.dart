import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_lists.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_search.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_service.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';

import 'helpers/fakes.dart';

List<String> _ids(List<GroupEntity> groups) => groups.map((g) => g.groupId).toList()..sort();

GroupEntity _group(String id, String owner, {String mode = 'approval', String category = 'general', String? name}) =>
    GroupEntity(groupId: id, groupName: name ?? 'Group $id', uid: owner, joinMode: mode, category: category);

void main() {
  late FakeGroupsBackend backend;
  late GroupService service;

  setUp(() {
    backend = FakeGroupsBackend();
    service = GroupService(backend);
    // me = "me". Bob owns two public groups and one private group.
    backend.addGroup(_group('mine', 'me'));
    backend.addGroup(_group('joined', 'bob'), memberUids: ['me']);
    backend.addGroup(_group('bob-public', 'bob'));
    backend.addGroup(_group('bob-public2', 'bob', category: 'fitness', name: 'Gym heroes'));
    backend.addGroup(_group('bob-private', 'bob', mode: 'inviteOnly'));
  });

  group('My groups', () {
    test('contains only groups I am a member of', () async {
      final mine = await service.watchMyGroups('me').first;
      expect(_ids(mine), ['joined', 'mine']);
    });

    test('never shows public or private groups of other people I have not joined', () async {
      final mine = await service.watchMyGroups('me').first;
      expect(_ids(mine), isNot(contains('bob-public')));
      expect(_ids(mine), isNot(contains('bob-public2')));
      expect(_ids(mine), isNot(contains('bob-private')));
    });

    test('a user with no memberships sees an empty list', () async {
      expect(await service.watchMyGroups('stranger').first, isEmpty);
    });

    test('does not list a group twice', () async {
      backend.addMember('joined', 'me'); // second membership write for the same group
      final mine = await service.watchMyGroups('me').first;
      expect(mine.where((g) => g.groupId == 'joined').length, 1);
    });

    test('a group I create appears automatically', () async {
      final stream = service.watchMyGroups('me');
      final seen = expectLater(
        stream,
        emitsThrough(predicate<List<GroupEntity>>((l) => _ids(l).contains('new-one'))),
      );
      backend.addGroup(_group('new-one', 'me'));
      await seen;
    });

    test('a group appears once my join request is approved (membership added)', () async {
      expect(_ids(await service.watchMyGroups('me').first), isNot(contains('bob-public')));
      backend.addMember('bob-public', 'me');
      expect(_ids(await service.watchMyGroups('me').first), contains('bob-public'));
    });

    test('leaving or being removed makes the group disappear', () async {
      await service.leaveGroup(backend.groups['joined']!, 'me');
      expect(_ids(await service.watchMyGroups('me').first), ['mine']);
    });

    test('a hidden group is left out but I stay a member', () async {
      await service.hideGroup('me', backend.groups['joined']!);
      expect(_ids(await service.watchMyGroups('me').first), ['mine']);
      expect(await backend.isMember('joined', 'me'), isTrue);
      await service.unhideGroup('me', 'joined');
      expect(_ids(await service.watchMyGroups('me').first), ['joined', 'mine']);
    });

    test('other people memberships do not leak into my list', () async {
      backend.addMember('bob-public', 'carol');
      expect(_ids(await service.watchMyGroups('me').first), ['joined', 'mine']);
      expect(_ids(await service.watchMyGroups('carol').first), ['bob-public']);
    });
  });

  group('Groups I manage', () {
    test('lists only groups I own and belong to', () async {
      final managed = await service.watchManagedGroups('me').first;
      expect(_ids(managed), ['mine']);
    });

    test('joined groups owned by others are not managed groups', () async {
      final managed = await service.watchManagedGroups('me').first;
      expect(_ids(managed), isNot(contains('joined')));
    });

    test('membership is separate from ownership: ownership alone is not enough', () async {
      // Bob owns 'bob-public' but has no membership record there.
      backend.members['bob-public']!.remove('bob');
      expect(_ids(await service.watchManagedGroups('bob').first), ['bob-private', 'bob-public2', 'joined']);
    });
  });

  group('Group discovery', () {
    test('lists public groups I have not joined', () async {
      final found = await service.watchDiscoverableGroups('me').first;
      expect(_ids(found), ['bob-public', 'bob-public2']);
    });

    test('never lists private groups', () async {
      final found = await service.watchDiscoverableGroups('me').first;
      expect(_ids(found), isNot(contains('bob-private')));
    });

    test('does not repeat groups I am already in', () async {
      final found = await service.watchDiscoverableGroups('me').first;
      expect(_ids(found), isNot(contains('joined')));
      expect(_ids(found), isNot(contains('mine')));
    });

    test('search matches name or exact identifier and can filter by category', () async {
      final found = await service.watchDiscoverableGroups('me').first;
      expect(_ids(GroupSearch.filterForDiscovery(found, 'gym')), ['bob-public2']);
      expect(_ids(GroupSearch.filterForDiscovery(found, 'bob-public')), ['bob-public']);
      expect(_ids(GroupSearch.filterForDiscovery(found, '', category: GroupCategories.fitness)),
          ['bob-public2']);
      expect(GroupSearch.filterForDiscovery(found, 'gym', category: GroupCategories.sports), isEmpty);
    });

    test('a group without a category counts as general', () {
      final legacy = GroupEntity(groupId: 'x', groupName: 'Old');
      expect(GroupSearch.filterForDiscovery([legacy], '', category: GroupCategories.general).length, 1);
      expect(GroupCategories.normalize('nonsense'), GroupCategories.general);
    });

    test('look up by id hides private groups from non-members', () async {
      expect(await service.findGroupById('bob-public', 'me'), isNotNull);
      expect(await service.findGroupById('bob-private', 'me'), isNull);
      expect(await service.findGroupById('bob-private', 'bob'), isNotNull);
      expect(await service.findGroupById('missing', 'me'), isNull);
      expect(await service.findGroupById('a/b', 'me'), isNull);
    });

    test('joining from discovery is a request, not a membership', () async {
      await backend.sendJoinRequest('bob-public', 'me');
      expect(_ids(await service.watchMyGroups('me').first), isNot(contains('bob-public')));
    });
  });

  group('Ownership, leaving and deleting', () {
    test('an owner cannot leave without handing the group over', () async {
      expect(service.leaveGroup(backend.groups['mine']!, 'me'), throwsStateError);
      expect(await backend.isMember('mine', 'me'), isTrue);
    });

    test('transferring ownership and leaving removes the group from my list', () async {
      backend.addMember('mine', 'dana');
      await service.transferOwnershipAndLeave('mine', 'dana');
      expect(_ids(await service.watchMyGroups('me').first), ['joined']);
      expect(_ids(await service.watchManagedGroups('dana').first), ['mine']);
      expect(backend.groups['mine']!.uid, 'dana');
      expect(backend.members['mine']!.values.where((r) => r == 'owner').length, 1);
    });

    test('the new owner must already be a member', () async {
      expect(service.transferOwnershipAndLeave('mine', 'nobody'), throwsStateError);
      expect(backend.groups['mine']!.uid, 'me');
    });

    test('deleting removes the group for everyone', () async {
      backend.addMember('mine', 'dana');
      await service.deleteGroup('mine');
      expect(_ids(await service.watchMyGroups('me').first), ['joined']);
      expect(_ids(await service.watchMyGroups('dana').first), isEmpty);
    });
  });
}
