import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_permissions.dart';

void main() {
  group('group role visibility rules', () {
    test('only owner can manage group details; moderator has restricted powers', () {
      expect(GroupPermissions.canManageDetails(isOwner: true, memberRole: 'member'), isTrue);
      expect(GroupPermissions.canManageDetails(isOwner: false, memberRole: 'moderator'), isFalse);
      expect(GroupPermissions.canManageDetails(isOwner: false, memberRole: 'member'), isFalse);
    });

    test('only owner can promote or demote another non-owner', () {
      expect(GroupPermissions.canChangeRole(actorRole: 'owner', targetRole: 'member', isSelf: false), isTrue);
      expect(GroupPermissions.canChangeRole(actorRole: 'owner', targetRole: 'moderator', isSelf: false), isTrue);
      expect(GroupPermissions.canChangeRole(actorRole: 'moderator', targetRole: 'member', isSelf: false), isFalse);
      expect(GroupPermissions.canChangeRole(actorRole: 'owner', targetRole: 'owner', isSelf: false), isFalse);
      expect(GroupPermissions.canChangeRole(actorRole: 'owner', targetRole: 'member', isSelf: true), isFalse);
    });

    test('moderator removes ordinary members; owner can remove moderators', () {
      expect(GroupPermissions.canRemoveMember(actorRole: 'moderator', targetRole: 'member', isSelf: false), isTrue);
      expect(GroupPermissions.canRemoveMember(actorRole: 'moderator', targetRole: 'moderator', isSelf: false), isFalse);
      expect(GroupPermissions.canRemoveMember(actorRole: 'owner', targetRole: 'moderator', isSelf: false), isTrue);
      expect(GroupPermissions.canRemoveMember(actorRole: 'owner', targetRole: 'owner', isSelf: false), isFalse);
      expect(GroupPermissions.canRemoveMember(actorRole: 'owner', targetRole: 'member', isSelf: true), isFalse);
    });
  });
}
