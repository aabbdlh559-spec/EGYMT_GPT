import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

import '../game_definition.dart';
import '../game_identity.dart';
import '../game_link.dart';
import '../game_room.dart';
import '../room_error_text.dart';
import '../room_repository.dart';

/// The waiting room of one match: who is in, the code and link to invite
/// others, and the host's start button. It does not know which game it is for
/// beyond the [GameDefinition].
class RoomLobbyPage extends StatefulWidget {
  final GameDefinition game;
  final String code;
  final String uid;
  final RoomRepository repository;

  const RoomLobbyPage({
    Key? key,
    required this.game,
    required this.code,
    required this.uid,
    required this.repository,
  }) : super(key: key);

  @override
  State<RoomLobbyPage> createState() => _RoomLobbyPageState();
}

class _RoomLobbyPageState extends State<RoomLobbyPage> {
  late final Stream<GameRoom?> _room = widget.repository.watchRoom(widget.code);
  late final Stream<List<GamePlayer>> _players = widget.repository.watchPlayers(widget.code);
  bool _leaving = false;

  String _statusText(AppLocalizations l10n, RoomStatus status) {
    switch (status) {
      case RoomStatus.waiting:
        return l10n.gameRoomStatusWaiting;
      case RoomStatus.playing:
        return l10n.gameRoomStatusPlaying;
      case RoomStatus.finished:
        return l10n.gameRoomStatusFinished;
      case RoomStatus.abandoned:
        return l10n.gameRoomStatusClosed;
    }
  }

  void _copy(String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _leave() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await widget.repository.leaveRoom(code: widget.code, uid: widget.uid);
      navigator.pop();
    } on RoomException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(roomErrorText(l10n, e.error))));
      if (mounted) setState(() => _leaving = false);
    }
  }

  void _enterTable(GameRoom room) {
    final builder = widget.game.sessionBuilder;
    final me = gameIdentityOf(context, widget.uid);
    if (builder == null || me == null) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (ctx) => builder(ctx, GameSessionArgs(roomCode: room.code, me: me)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(widget.game.title(l10n))),
      body: StreamBuilder<GameRoom?>(
        stream: _room,
        builder: (context, roomSnap) {
          if (roomSnap.hasError) return loadErrorView(l10n.gameErrFailed);
          if (roomSnap.connectionState == ConnectionState.waiting && !roomSnap.hasData) {
            return EgymtLoading();
          }
          final room = roomSnap.data;
          if (room == null) {
            return EgymtEmptyState(icon: Icons.meeting_room_outlined, message: l10n.gameRoomClosed);
          }
          return _body(context, l10n, room);
        },
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n, GameRoom room) {
    final link = GameLink(gameType: room.gameType, code: room.code).toShareText();
    final isHost = room.hostUid == widget.uid;
    final inRoom = room.hasPlayer(widget.uid);
    final canStart = isHost &&
        room.status == RoomStatus.waiting &&
        room.playerCount >= widget.game.minPlayers &&
        widget.game.hasTable;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        EgymtCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(_statusText(l10n, room.status),
                        style: TextStyle(color: egOrange, fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                  Text(l10n.gameRoomPlayers(room.playerCount, room.maxPlayers),
                      style: TextStyle(color: egMuted, fontSize: 13)),
                ],
              ),
              SizedBox(height: 14),
              Text(l10n.gameRoomCodeLabel, style: TextStyle(color: egMuted, fontSize: 12)),
              SizedBox(height: 4),
              Directionality(
                textDirection: TextDirection.ltr,
                child: SelectableText(
                  room.code,
                  style: TextStyle(
                      color: egText, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 4),
                ),
              ),
              SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: EgymtButton(
                      label: l10n.gameCopyCode,
                      icon: Icons.copy,
                      outlined: true,
                      onTap: () => _copy(room.code, l10n.gameCodeCopied),
                    ),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: EgymtButton(
                      label: l10n.gameCopyLink,
                      icon: Icons.link,
                      outlined: true,
                      onTap: () => _copy(link, l10n.gameLinkCopied),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: 16),
        StreamBuilder<List<GamePlayer>>(
          stream: _players,
          builder: (context, snap) {
            final players = snap.data ?? <GamePlayer>[];
            return Column(
              children: [
                for (var seat = 0; seat < room.maxPlayers; seat++) ...[
                  _seatTile(l10n, room, players, seat),
                  SizedBox(height: 8),
                ],
              ],
            );
          },
        ),
        SizedBox(height: 12),
        if (room.status == RoomStatus.playing && widget.game.hasTable && inRoom)
          EgymtButton(
            label: l10n.gameEnterTable,
            icon: Icons.play_arrow_rounded,
            onTap: () => _enterTable(room),
          ),
        if (isHost && room.status == RoomStatus.waiting) ...[
          EgymtButton(
            label: l10n.gameStart,
            icon: Icons.play_arrow_rounded,
            onTap: canStart ? () => _enterTable(room) : null,
          ),
          SizedBox(height: 8),
          Text(
            !widget.game.hasTable
                ? l10n.gameTableNotReady
                : l10n.gameStartNeedPlayers(widget.game.minPlayers),
            textAlign: TextAlign.center,
            style: TextStyle(color: egMuted, fontSize: 12.5, height: 1.4),
          ),
          SizedBox(height: 12),
        ],
        if (inRoom && room.status == RoomStatus.waiting)
          EgymtButton(
            label: l10n.gameLeaveRoom,
            icon: Icons.logout,
            outlined: true,
            danger: true,
            busy: _leaving,
            onTap: _leave,
          ),
      ],
    );
  }

  Widget _seatTile(AppLocalizations l10n, GameRoom room, List<GamePlayer> players, int seat) {
    // Players are shown in the order they joined; the match assigns real seats
    // from that same order when it starts.
    final GamePlayer? player = seat < players.length ? players[seat] : null;
    if (player == null) {
      return EgymtCard(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.person_outline, color: egMuted, size: 40),
            SizedBox(width: 12),
            Text(l10n.gameWaitingSeat, style: TextStyle(color: egMuted, fontSize: 14)),
          ],
        ),
      );
    }
    final p = player;
    return EgymtCard(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          EgymtAvatar(
            imageUrl: p.profileUrl.isEmpty ? null : p.profileUrl,
            avatarIndex: p.avatarIndex,
            userId: p.uid,
            size: 44,
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(p.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: egText, fontSize: 15, fontWeight: FontWeight.w600)),
          ),
          if (p.uid == room.hostUid)
            Text(l10n.gameHostBadge,
                style: TextStyle(color: egOrange, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
