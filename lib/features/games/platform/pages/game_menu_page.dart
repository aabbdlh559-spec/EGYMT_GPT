import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

import '../game_definition.dart';
import '../game_room.dart';
import '../room_actions.dart';
import 'open_rooms_page.dart';

/// The four entry points of one game: play now, create, join, open rooms.
class GameMenuPage extends StatefulWidget {
  final GameDefinition game;
  final RoomActions actions;
  const GameMenuPage({
    Key? key,
    required this.game,
    required this.actions,
  }) : super(key: key);

  @override
  State<GameMenuPage> createState() => _GameMenuPageState();
}

class _GameMenuPageState extends State<GameMenuPage> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final choice = await showModalBottomSheet<_CreateChoice>(
      context: context,
      backgroundColor: egCharcoal,
      isScrollControlled: true,
      builder: (_) => _CreateRoomSheet(game: widget.game),
    );
    if (choice == null || !mounted) return;
    await _run(() => widget.actions.create(
          context,
          widget.game,
          visibility: choice.visibility,
          maxPlayers: choice.maxPlayers,
        ));
  }

  Future<void> _join() async {
    final l10n = context.l10n;
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.gameJoinRoom),
        content: TextField(
          controller: controller,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(hintText: l10n.gameRoomCodeHint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: Text(l10n.gameJoinConfirm),
          ),
        ],
      ),
    );
    if (raw == null || raw.trim().isEmpty || !mounted) return;
    await _run(() => widget.actions.joinFromText(context, widget.game, raw));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final game = widget.game;
    return Scaffold(
      appBar: AppBar(title: Text(game.title(l10n))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          EgymtCard(
            child: Row(
              children: [
                Icon(game.icon, size: 40, color: egOrange),
                SizedBox(width: 14),
                Expanded(
                  child: Text(game.description(l10n),
                      style: TextStyle(color: egMuted, fontSize: 13.5, height: 1.5)),
                ),
              ],
            ),
          ),
          SizedBox(height: 16),
          EgymtButton(
            label: l10n.gamePlayNow,
            icon: Icons.play_arrow_rounded,
            busy: _busy,
            onTap: () => _run(() => widget.actions.quickPlay(context, game)),
          ),
          SizedBox(height: 16),
          EgymtCard(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                EgymtTile(
                  icon: Icons.add_circle_outline,
                  title: l10n.gameCreateRoom,
                  subtitle: l10n.gameCreateRoomHint,
                  onTap: _busy ? null : _create,
                ),
                Divider(color: egBorder, height: 1),
                EgymtTile(
                  icon: Icons.meeting_room_outlined,
                  title: l10n.gameJoinRoom,
                  subtitle: l10n.gameJoinRoomHint,
                  onTap: _busy ? null : _join,
                ),
                Divider(color: egBorder, height: 1),
                EgymtTile(
                  icon: Icons.groups_outlined,
                  title: l10n.gameOpenRooms,
                  subtitle: l10n.gameOpenRoomsHint,
                  onTap: _busy
                      ? null
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => OpenRoomsPage(game: game, actions: widget.actions),
                            ),
                          ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateChoice {
  final RoomVisibility visibility;
  final int maxPlayers;
  const _CreateChoice(this.visibility, this.maxPlayers);
}

class _CreateRoomSheet extends StatefulWidget {
  final GameDefinition game;
  const _CreateRoomSheet({Key? key, required this.game}) : super(key: key);

  @override
  State<_CreateRoomSheet> createState() => _CreateRoomSheetState();
}

class _CreateRoomSheetState extends State<_CreateRoomSheet> {
  RoomVisibility _visibility = RoomVisibility.public;
  late int _max = widget.game.defaultMaxPlayers;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final game = widget.game;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.gameCreateRoom,
                style: TextStyle(color: egText, fontSize: 18, fontWeight: FontWeight.w700)),
            SizedBox(height: 16),
            Wrap(
              spacing: 10,
              children: [
                ChoiceChip(
                  label: Text(l10n.gameVisibilityPublic),
                  selected: _visibility == RoomVisibility.public,
                  onSelected: (_) => setState(() => _visibility = RoomVisibility.public),
                ),
                ChoiceChip(
                  label: Text(l10n.gameVisibilityPrivate),
                  selected: _visibility == RoomVisibility.private,
                  onSelected: (_) => setState(() => _visibility = RoomVisibility.private),
                ),
              ],
            ),
            SizedBox(height: 8),
            Text(
              _visibility == RoomVisibility.public
                  ? l10n.gameVisibilityPublicHint
                  : l10n.gameVisibilityPrivateHint,
              style: TextStyle(color: egMuted, fontSize: 12.5, height: 1.4),
            ),
            SizedBox(height: 16),
            Text(l10n.gameMaxPlayers, style: TextStyle(color: egText, fontSize: 14)),
            Wrap(
              spacing: 8,
              children: [
                for (var n = game.minPlayers; n <= game.maxPlayers; n++)
                  ChoiceChip(
                    label: Text('$n'),
                    selected: _max == n,
                    onSelected: (_) => setState(() => _max = n),
                  ),
              ],
            ),
            SizedBox(height: 20),
            EgymtButton(
              label: l10n.gameCreateConfirm,
              onTap: () => Navigator.pop(context, _CreateChoice(_visibility, _max)),
            ),
          ],
        ),
      ),
    );
  }
}
