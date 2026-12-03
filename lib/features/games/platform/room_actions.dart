import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

import 'game_definition.dart';
import 'game_identity.dart';
import 'game_link.dart';
import 'game_room.dart';
import 'pages/room_lobby_page.dart';
import 'room_code.dart';
import 'room_error_text.dart';
import 'room_repository.dart';

/// Shared flows used by the menu, the open-rooms list and incoming links, so
/// every entry point behaves the same for public, private and group rooms.
class RoomActions {
  final RoomRepository repository;
  final String uid;

  const RoomActions({required this.repository, required this.uid});

  void _toast(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> openLobby(BuildContext context, GameDefinition game, String code) {
    return Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RoomLobbyPage(game: game, code: code, uid: uid, repository: repository),
      ),
    );
  }

  Future<void> quickPlay(BuildContext context, GameDefinition game) async {
    final me = gameIdentityOf(context, uid);
    if (me == null) return _toast(context, context.l10n.gameNoProfile);
    final l10n = context.l10n;
    try {
      final code = await repository.quickPlay(
        gameType: game.id,
        maxPlayers: game.defaultMaxPlayers,
        me: me,
      );
      if (!context.mounted) return;
      await openLobby(context, game, code);
    } on RoomException catch (e) {
      if (context.mounted) _toast(context, roomErrorText(l10n, e.error));
    }
  }

  Future<void> create(
    BuildContext context,
    GameDefinition game, {
    required RoomVisibility visibility,
    required int maxPlayers,
    String? groupId,
  }) async {
    final me = gameIdentityOf(context, uid);
    if (me == null) return _toast(context, context.l10n.gameNoProfile);
    final l10n = context.l10n;
    try {
      final code = await repository.createRoom(
        gameType: game.id,
        visibility: visibility,
        maxPlayers: maxPlayers,
        me: me,
        groupId: groupId,
      );
      if (!context.mounted) return;
      await openLobby(context, game, code);
    } on RoomException catch (e) {
      if (context.mounted) _toast(context, roomErrorText(l10n, e.error));
    }
  }

  /// Joins from a typed code or a pasted/tapped link.
  Future<void> joinFromText(
    BuildContext context,
    GameDefinition game,
    String raw,
  ) async {
    final l10n = context.l10n;
    final link = GameLink.parse(raw);
    if (link != null && link.gameType != game.id) {
      return _toast(context, l10n.gameErrNotFound);
    }
    final code = link != null ? link.code : RoomCode.normalize(raw);
    return joinByCode(context, game, code);
  }

  Future<void> joinByCode(BuildContext context, GameDefinition game, String code) async {
    final me = gameIdentityOf(context, uid);
    if (me == null) return _toast(context, context.l10n.gameNoProfile);
    final l10n = context.l10n;
    try {
      final room = await repository.joinRoom(code: code, me: me);
      if (room.gameType != game.id) {
        return _toast(context, l10n.gameErrNotFound);
      }
      if (!context.mounted) return;
      await openLobby(context, game, room.code);
    } on RoomException catch (e) {
      if (context.mounted) _toast(context, roomErrorText(l10n, e.error));
    }
  }
}

GameDefinition? findGame(List<GameDefinition> games, String id) {
  for (final game in games) {
    if (game.id == id) return game;
  }
  return null;
}
