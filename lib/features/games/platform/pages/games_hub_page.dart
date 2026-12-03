import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

import '../game_definition.dart';
import '../room_actions.dart';
import '../room_repository.dart';
import 'game_menu_page.dart';

/// The "Games" tab: every game the platform offers.
class GamesHubPage extends StatelessWidget {
  final String uid;
  final List<GameDefinition> games;
  final RoomRepository repository;

  const GamesHubPage({
    Key? key,
    required this.uid,
    required this.games,
    required this.repository,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (games.isEmpty) {
      return EgymtEmptyState(icon: Icons.sports_esports_outlined, message: l10n.gamesNone);
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        EgymtSectionTitle(l10n.gamesHubSubtitle),
        SizedBox(height: 10),
        for (final game in games) ...[
          _GameCard(
            game: game,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GameMenuPage(
                  game: game,
                  actions: RoomActions(repository: repository, uid: uid),
                ),
              ),
            ),
          ),
          SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _GameCard extends StatelessWidget {
  final GameDefinition game;
  final VoidCallback onTap;

  const _GameCard({Key? key, required this.game, required this.onTap}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: EgymtCard(
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: egSurface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(game.icon, size: 30, color: egOrange),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(game.title(l10n),
                      style: TextStyle(color: egText, fontSize: 18, fontWeight: FontWeight.w700)),
                  SizedBox(height: 4),
                  Text(game.description(l10n),
                      style: TextStyle(color: egMuted, fontSize: 13, height: 1.4)),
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
