import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_service.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_logic.dart';

class SingleItemStoriesStatusWidget extends StatelessWidget {
  final UserEntity user;
  final VoidCallback? onTap;
  final VoidCallback? onProfileTap;
  final PresenceData? presence;
  final Widget? trailing;

  /// False hides the online / last-seen line (presence is not enabled yet).
  final bool showPresence;

  const SingleItemStoriesStatusWidget({
    Key? key,
    required this.user,
    this.onTap,
    this.onProfileTap,
    this.presence,
    this.trailing,
    this.showPresence = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final status = user.customStatus.isEmpty ? context.l10n.userDefaultStatus : user.customStatus;
    final now = DateTime.now();
    final presenceStatus = presence == null
        ? const PresenceStatus(PresenceKind.offline)
        : presence!.statusAt(now);
    final online = presenceStatus.isOnline;
    final presenceLabel = presenceText(context, presenceStatus);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: egBorder)),
      ),
      child: Row(
        children: [
          GestureDetector(onTap: onProfileTap, child: EgymtAvatar(imageUrl: user.profileUrl, avatarIndex: user.avatarIndex, cacheKey: user.uid)),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onProfileTap,
                  child: Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: egText),
                ),
                ),
                SizedBox(height: 3),
                Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: egMuted),
                ),
                if (showPresence) ...[
                  SizedBox(height: 2),
                  Text(
                    presenceLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: online ? egOnline : egMuted),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    ),
    );
  }
}
