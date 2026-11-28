import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/groups/groups_backend.dart';
import 'package:self_host_group_chat_app/features/domain/entities/single_chat_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';
import 'package:self_host_group_chat_app/page_const.dart';

/// Asks for an invite code, uses it, and opens the group chat. An invite is the
/// only way into a private group; using one makes the group appear in "My groups".
Future<void> joinGroupByInvite(
  BuildContext context, {
  required GroupsBackend backend,
  required String uid,
}) async {
  final l10n = context.l10n;
  final controller = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.groupsJoinByInvite),
      content: TextField(
        controller: controller,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        decoration: InputDecoration(hintText: l10n.groupsInviteCodeHint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l10n.cancel)),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text.trim().toUpperCase()),
          child: Text(l10n.groupsInviteAccept),
        ),
      ],
    ),
  );
  if (code == null || code.isEmpty || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final username = currentUserName(context, uid);
  try {
    final result = await backend.acceptInvite(code, uid);
    messenger.showSnackBar(SnackBar(content: Text(l10n.groupsInviteAccepted)));
    navigator.pushNamed(
      PageConst.singleChatPage,
      arguments: SingleChatEntity(
        username: username,
        groupId: result.groupId,
        groupName: result.groupName,
        uid: uid,
      ),
    );
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.groupsInviteFailed)));
  }
}
