import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';

import 'platform/game_definition.dart';
import 'uno/uno_game_page.dart';

/// The games EGYMT ships. Adding a game = adding one definition here; rooms,
/// invites and the lobby need no change. The UNO table (`sessionBuilder`) is
/// attached in a later phase; until then rooms work but matches cannot start.
final List<GameDefinition> builtInGames = <GameDefinition>[
  GameDefinition(
    id: 'uno',
    icon: Icons.style_outlined,
    minPlayers: 2,
    maxPlayers: 6,
    defaultMaxPlayers: 4,
    title: (AppLocalizations l10n) => l10n.gameUnoTitle,
    description: (AppLocalizations l10n) => l10n.gameUnoDescription,
    sessionBuilder: (context, args) => UnoGamePage(args: args),
  ),
];
