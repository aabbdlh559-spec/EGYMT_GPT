import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

import '../game_definition.dart';
import '../game_room.dart';
import '../room_actions.dart';

/// Public rooms that are still waiting for players, updated live.
class OpenRoomsPage extends StatelessWidget {
  final GameDefinition game;
  final RoomActions actions;

  const OpenRoomsPage({Key? key, required this.game, required this.actions}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.gameOpenRooms)),
      body: StreamBuilder<List<GameRoom>>(
        stream: actions.repository.watchOpenRooms(game.id),
        builder: (context, snapshot) {
          if (snapshot.hasError) return loadErrorView(l10n.gameOpenRoomsError);
          if (!snapshot.hasData) return EgymtLoading();
          final rooms = snapshot.data!;
          if (rooms.isEmpty) {
            return EgymtEmptyState(icon: Icons.meeting_room_outlined, message: l10n.gameNoOpenRooms);
          }
          return ListView.separated(
            padding: EdgeInsets.all(16),
            itemCount: rooms.length,
            separatorBuilder: (_, __) => SizedBox(height: 10),
            itemBuilder: (context, index) {
              final room = rooms[index];
              return EgymtCard(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    EgymtAvatar(avatarIndex: room.hostAvatarIndex, userId: room.hostUid, size: 44),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.gameOpenRoomHostedBy(room.hostName.isEmpty ? room.code : room.hostName),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: egText, fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                          SizedBox(height: 3),
                          Text(
                            l10n.gameRoomPlayers(room.playerCount, room.maxPlayers),
                            style: TextStyle(color: egMuted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 8),
                    SizedBox(
                      width: 96,
                      child: EgymtButton(
                        label: l10n.gameJoinConfirm,
                        onTap: room.hasPlayer(actions.uid)
                            ? null
                            : () => actions.joinByCode(context, game, room.code),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
