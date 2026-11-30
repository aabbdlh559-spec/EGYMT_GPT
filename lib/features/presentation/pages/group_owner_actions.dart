import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_service.dart';
import 'package:self_host_group_chat_app/features/data/groups/groups_backend.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// What an owner can do instead of just disappearing from their own group:
/// delete it (with a confirmation) or hand it to another member and leave.
/// Both end with the group gone from the owner's "My groups" and "Groups I manage".

/// A normal member leaves after a confirmation. Returns true when they left.
Future<bool> leaveGroupFlow(
  BuildContext context,
  GroupService service,
  GroupEntity group,
  String uid,
) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.groupLeaveTitle),
      content: Text(l10n.groupLeaveBody(group.groupName)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.groupLeaveAction, style: TextStyle(color: egError)),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  try {
    await service.leaveGroup(group, uid);
    messenger.showSnackBar(SnackBar(content: Text(l10n.groupLeft)));
    return true;
  } on FirebaseException catch (error) {
    debugPrint('EGYMT leave group failed: ${error.code} ${error.message}');
    messenger.showSnackBar(SnackBar(content: Text('${l10n.groupLeaveFailed} (${error.code})')));
    return false;
  } catch (error) {
    debugPrint('EGYMT leave group failed: $error');
    messenger.showSnackBar(SnackBar(content: Text(l10n.groupLeaveFailed)));
    return false;
  }
}

/// Asks for confirmation, then deletes the group and everything under it.
/// Returns true when the group was deleted.
Future<bool> deleteGroupFlow(
  BuildContext context,
  GroupService service,
  String groupId,
) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.gmDeleteGroupTitle),
      content: Text(l10n.gmDeleteGroupBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.gmDeleteGroup, style: TextStyle(color: egError)),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  try {
    await service.deleteGroup(groupId);
    messenger.showSnackBar(SnackBar(content: Text(l10n.gmDeleteGroupSuccess)));
    return true;
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.gmDeleteGroupFailed)));
    return false;
  }
}

/// The owner picks another member, confirms, and the group is handed over; the
/// owner then leaves. Returns true when it happened.
Future<bool> transferAndLeaveFlow(
  BuildContext context,
  GroupService service,
  GroupEntity group,
  String uid,
) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);

  List<GroupMemberInfo>? loaded;
  try {
    loaded = await service.membersOf(group.groupId);
  } catch (error) {
    debugPrint('EGYMT transfer member list failed: $error');
    loaded = null;
  }
  if (loaded == null) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.groupTransferLoadFailed)));
    return false;
  }
  final members = loaded;
  if (!context.mounted) return false;

  final candidates = members.where((member) => member.uid != uid).toList()
    ..sort((a, b) {
      final byRole = (a.role == 'moderator' ? 0 : 1).compareTo(b.role == 'moderator' ? 0 : 1);
      return byRole != 0 ? byRole : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  if (candidates.isEmpty) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.groupTransferNoMembers)));
    return false;
  }

  final chosen = await showDialog<GroupMemberInfo>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: Text(l10n.groupTransferTitle),
      children: [
        for (final member in candidates)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, member),
            child: Text(member.name.isEmpty ? member.uid : member.name),
          ),
      ],
    ),
  );
  if (chosen == null || !context.mounted) return false;

  final chosenName = chosen.name.isEmpty ? chosen.uid : chosen.name;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.groupTransferConfirmTitle),
      content: Text(l10n.groupTransferConfirmBody(chosenName)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.groupTransferConfirmAction),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;

  try {
    await service.transferOwnershipAndLeave(group.groupId, chosen.uid);
    messenger.showSnackBar(SnackBar(content: Text(l10n.groupTransferSuccess)));
    return true;
  } on FirebaseException catch (error) {
    debugPrint('EGYMT ownership transfer failed: ${error.code} ${error.message}');
    messenger.showSnackBar(SnackBar(content: Text('${l10n.groupTransferFailed} (${error.code})')));
    return false;
  } catch (error) {
    debugPrint('EGYMT ownership transfer failed: $error');
    messenger.showSnackBar(SnackBar(content: Text(l10n.groupTransferFailed)));
    return false;
  }
}

/// Owner pressed "leave": explain that an owner cannot just leave and offer the
/// two safe ways out. Returns true when the group was transferred or deleted.
Future<bool> ownerLeaveFlow(
  BuildContext context,
  GroupService service,
  GroupEntity group,
  String uid,
) async {
  final l10n = context.l10n;
  final choice = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.groupOwnerLeaveTitle),
      content: Text(l10n.groupOwnerLeaveBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, 'delete'),
          child: Text(l10n.gmDeleteGroup, style: TextStyle(color: egError)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, 'transfer'),
          child: Text(l10n.groupOwnerTransferAction),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return false;
  if (choice == 'delete') return deleteGroupFlow(context, service, group.groupId);
  return transferAndLeaveFlow(context, service, group, uid);
}
