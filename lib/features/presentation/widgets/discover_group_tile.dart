import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// A group row for discovery. It shows only public information (name, image and
/// category) and never the group's latest message.
class DiscoverGroupTile extends StatelessWidget {
  final GroupEntity group;
  final VoidCallback onTap;

  const DiscoverGroupTile({Key? key, required this.group, required this.onTap})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: egBorder)),
        ),
        child: Row(
          children: [
            EgymtGroupEmblem(index: group.groupEmblemIndex, imageUrl: group.groupProfileImage),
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
                    groupCategoryLabel(context.l10n, group.category),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: egMuted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: egMuted),
          ],
        ),
      ),
    );
  }
}
