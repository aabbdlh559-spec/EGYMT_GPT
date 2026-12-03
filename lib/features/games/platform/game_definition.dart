import 'package:flutter/widgets.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';

import 'game_room.dart';

/// What a game table receives when a match is opened from a room.
class GameSessionArgs {
  final String roomCode;
  final GameIdentity me;
  const GameSessionArgs({required this.roomCode, required this.me});
}

typedef GameSessionBuilder = Widget Function(BuildContext context, GameSessionArgs args);

/// Everything the platform needs to know about one game. Rooms, invites and
/// the lobby are identical for every game; only this description differs.
class GameDefinition {
  /// Stable id stored in room documents and invite links (for example `uno`).
  final String id;
  final IconData icon;
  final int minPlayers;
  final int maxPlayers;
  final int defaultMaxPlayers;
  final String Function(AppLocalizations l10n) title;
  final String Function(AppLocalizations l10n) description;

  /// Opens the game table. Null while a game's table is not shipped yet; the
  /// lobby then still works but starting a match is disabled.
  final GameSessionBuilder? sessionBuilder;

  const GameDefinition({
    required this.id,
    required this.icon,
    required this.minPlayers,
    required this.maxPlayers,
    required this.defaultMaxPlayers,
    required this.title,
    required this.description,
    this.sessionBuilder,
  });

  bool get hasTable => sessionBuilder != null;
}
