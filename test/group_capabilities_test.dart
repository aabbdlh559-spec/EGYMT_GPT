import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_capabilities.dart';

void main() {
  group('with the published rules (default flags)', () {
    const policy = GroupActionPolicy();

    test('every operation that firestore.rules refuses is switched off', () {
      expect(GroupCapabilities.memberList, isFalse);
      expect(GroupCapabilities.memberRemoval, isFalse);
      expect(GroupCapabilities.memberRoleChange, isFalse);
      expect(GroupCapabilities.groupEdit, isFalse);
      expect(GroupCapabilities.messageEdit, isFalse);
      expect(GroupCapabilities.messageDelete, isFalse);
    });

    test('leaving and deleting are on: they use member self-delete and trusted Cloud Functions', () {
      expect(GroupCapabilities.leaveGroup, isTrue);
      expect(GroupCapabilities.deleteGroup, isTrue);
    });

    test('nobody sees edit or delete controls, whatever their role', () {
      expect(policy.canEditDetails(isOwner: true, role: 'owner'), isFalse);
      expect(policy.canEditDetails(isOwner: false, role: 'moderator'), isFalse);
      expect(policy.canEditMessage(isMine: true), isFalse);
      expect(policy.canDeleteMessage(isMine: true, isModerator: true), isFalse);
    });
  });

  group('once the matching rules are published (flags on)', () {
    const policy = GroupActionPolicy(GroupCapabilitySet(
      groupEdit: true,
      messageEdit: true,
      messageDelete: true,
    ));

    test('details can be edited by the owner and moderators only', () {
      expect(policy.canEditDetails(isOwner: true, role: 'owner'), isTrue);
      expect(policy.canEditDetails(isOwner: false, role: 'moderator'), isTrue);
      expect(policy.canEditDetails(isOwner: false, role: 'member'), isFalse);
    });

    test('only your own messages can be edited', () {
      expect(policy.canEditMessage(isMine: true), isTrue);
      expect(policy.canEditMessage(isMine: false), isFalse);
    });

    test('messages can be deleted by their author or a moderator', () {
      expect(policy.canDeleteMessage(isMine: true, isModerator: false), isTrue);
      expect(policy.canDeleteMessage(isMine: false, isModerator: true), isTrue);
      expect(policy.canDeleteMessage(isMine: false, isModerator: false), isFalse);
    });
  });

  group('member management', () {
    test('with the published rules nobody can remove members or change roles', () {
      const policy = GroupActionPolicy();
      expect(policy.listsMembers, isFalse);
      expect(policy.deletesMessages, isFalse);
      expect(
        policy.canRemoveMember(actorRole: 'owner', targetRole: 'member', isSelf: false),
        isFalse,
      );
      expect(
        policy.canChangeRole(actorRole: 'owner', targetRole: 'member', isSelf: false),
        isFalse,
      );
    });

    test('with the rules published, role permissions still apply', () {
      const policy = GroupActionPolicy(GroupCapabilitySet(
        memberList: true,
        memberRemoval: true,
        memberRoleChange: true,
      ));
      expect(policy.listsMembers, isTrue);
      expect(policy.canRemoveMember(actorRole: 'owner', targetRole: 'member', isSelf: false), isTrue);
      expect(policy.canRemoveMember(actorRole: 'moderator', targetRole: 'moderator', isSelf: false), isFalse);
      expect(policy.canChangeRole(actorRole: 'owner', targetRole: 'member', isSelf: false), isTrue);
      expect(policy.canChangeRole(actorRole: 'moderator', targetRole: 'member', isSelf: false), isFalse);
    });
  });
}
