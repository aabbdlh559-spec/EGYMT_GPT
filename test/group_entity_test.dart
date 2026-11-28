import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';

void main() {
  test('group equality supports a missing creation timestamp', () {
    final first = GroupEntity(groupId: 'g1', groupName: 'Group');
    final second = GroupEntity(groupId: 'g1', groupName: 'Group');
    expect(first == second, isTrue);
  });
  test('group join mode is part of the group entity', () {
    final approval = GroupEntity(groupId: 'g1', joinMode: 'approval');
    final inviteOnly = GroupEntity(groupId: 'g1', joinMode: 'inviteOnly');
    expect(approval.joinMode, 'approval');
    expect(inviteOnly.joinMode, 'inviteOnly');
    expect(approval == inviteOnly, isFalse);
  });
  test('read-only setting is part of group equality', () {
    final normal = GroupEntity(groupId: 'g1', readOnly: false);
    final announcements = GroupEntity(groupId: 'g1', readOnly: true);
    expect(normal.readOnly, isFalse);
    expect(announcements.readOnly, isTrue);
    expect(normal == announcements, isFalse);
  });
}
