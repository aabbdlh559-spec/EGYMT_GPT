import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

class SingleItemGroupWidget extends StatelessWidget {
  final GroupEntity group;
  final VoidCallback onTap;
  final VoidCallback? onHide;
  final VoidCallback? onLeave;

  const SingleItemGroupWidget({
    Key? key,
    required this.group,
    required this.onTap,
    this.onHide,
    this.onLeave,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final lastMessage = group.lastMessage.isEmpty ? context.l10n.groupNoMessages : group.lastMessage;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: egBorder)),
        ),
        child: Row(
          children: [
            EgymtAvatar(imageUrl: group.groupProfileImage),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.groupName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: egText),
                  ),
                  SizedBox(height: 3),
                  Text(
                    lastMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: egMuted),
                  ),
                ],
              ),
            ),
            if (onHide != null || onLeave != null)
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'hide') onHide?.call();
                  if (value == 'leave') onLeave?.call();
                },
                itemBuilder: (_) => [
                  if (onHide != null)
                    PopupMenuItem(value: 'hide', child: Text(context.l10n.groupHideAction)),
                  if (onLeave != null)
                    PopupMenuItem(value: 'leave', child: Text(context.l10n.groupLeaveAction)),
                ],
              )
            else
              Icon(Icons.chevron_right, color: egMuted),
          ],
        ),
      ),
    );
  }
}
