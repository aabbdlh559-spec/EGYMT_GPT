import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_search.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';

void main() {
  final groups = [
    GroupEntity(groupId: '1', groupName: 'Developers Yemen'),
    GroupEntity(groupId: '2', groupName: 'Friends'),
    GroupEntity(groupId: '3', groupName: 'Yemen News'),
  ];

  test('empty query returns all groups', () {
    expect(GroupSearch.filter(groups, '').map((g) => g.groupId), ['1', '2', '3']);
    expect(GroupSearch.filter(groups, '   ').length, 3);
  });

  test('matches text anywhere in the group name', () {
    expect(GroupSearch.filter(groups, 'men').map((g) => g.groupId), ['1', '3']);
  });

  test('search is case-insensitive and trims whitespace', () {
    expect(GroupSearch.filter(groups, '  yEmEn ').map((g) => g.groupId), ['1', '3']);
  });

  test('returns no results when nothing matches', () {
    expect(GroupSearch.filter(groups, 'football'), isEmpty);
  });
}
