import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:egymt_ai_quiz/egymt_ai_quiz.dart';
import 'package:self_host_group_chat_app/features/games/built_in_games.dart';
import 'package:self_host_group_chat_app/features/games/platform/pages/game_menu_page.dart';
import 'package:self_host_group_chat_app/features/games/platform/room_actions.dart';
import 'package:self_host_group_chat_app/features/games/platform/room_repository.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_service.dart';
import 'package:self_host_group_chat_app/features/data/users/user_directory_service.dart';
import 'package:self_host_group_chat_app/features/data/rules/proposed_rules_features.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/locale/locale_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/account_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/user/user_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/friends_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/groups_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/message_notifications_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/customTabBar.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';

class HomePage extends StatefulWidget {
  final String uid;

  const HomePage({Key? key, required this.uid}) : super(key: key);

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  PresenceTracker? _presenceTracker;
  late final RoomRepository _gameRepository =
      FirestoreRoomRepository(FirebaseFirestore.instance);
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _messageChats;
  StreamSubscription<UserEntity?>? _directorySync;
  TextEditingController _searchTextController = TextEditingController();
  PageController _pageController = PageController(initialPage: 0);

  List<Widget> get pages => [
        GroupsPage(uid: widget.uid, query: _searchTextController.text),
        FriendsPage(uid: widget.uid, query: _searchTextController.text),
        _gamesPage(),
      ];

  int _currentPageIndex = 0;
  bool _isSearch = false;

  Widget _messageNotificationsButton() {
    final l10n = AppLocalizations.of(context)!;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _messageChats,
      builder: (context, snapshot) {
        var count = 0;
        if (snapshot.hasData) {
          count = snapshot.data!.docs.where((doc) {
            final data = doc.data();
            final message = data['lastMessage'];
            return data['lastSenderId'] != widget.uid &&
                message is String &&
                message.trim().isNotEmpty;
          }).length;
        }
        return IconButton(
          tooltip: l10n.homeNotifications,
          onPressed: () => push(
            context: context,
            widget: MessageNotificationsPage(uid: widget.uid),
          ),
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.notifications_none),
              if (count > 0)
                PositionedDirectional(
                  top: -3,
                  end: -5,
                  child: Container(
                    constraints: BoxConstraints(minWidth: 17, minHeight: 17),
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: egOrange,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      count > 9 ? '9+' : '$count',
                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _gamesPage() {
    final l10n = AppLocalizations.of(context)!;
    final user = FirebaseAuth.instance.currentUser;
    final functionUrl = const String.fromEnvironment('QUIZ_FUNCTION_URL');
    final anonKey = const String.fromEnvironment('QUIZ_ANON_KEY');
    final uno = builtInGames.first;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        EgymtCard(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.psychology_alt_rounded, size: 58, color: egOrange),
              const SizedBox(height: 16),
              Text(l10n.aiQuizTitle,
                style: TextStyle(color: egText, fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Text(l10n.aiQuizDescription, textAlign: TextAlign.center,
                style: TextStyle(color: egMuted, fontSize: 14, height: 1.5)),
              const SizedBox(height: 20),
              if (user == null)
                Text(l10n.signInToPlay, textAlign: TextAlign.center,
                  style: TextStyle(color: egMuted))
              else if (functionUrl.isEmpty)
                Text(l10n.quizServiceNotConfigured, textAlign: TextAlign.center,
                  style: TextStyle(color: egMuted, height: 1.5))
              else
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: egOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14)),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(l10n.playNow),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => QuizEntry(
                        functionUrl: functionUrl,
                        anonKey: anonKey.isEmpty ? null : anonKey,
                        uid: user.uid,
                        displayName: user.displayName ?? l10n.defaultPlayerName,
                        tokenProvider: () => user.getIdToken(),
                      ))),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => GameMenuPage(
              game: uno,
              actions: RoomActions(repository: _gameRepository, uid: widget.uid),
            ))),
          child: EgymtCard(
            child: Row(
              children: [
                Container(
                  width: 56, height: 56,
                  decoration: BoxDecoration(color: egSurface,
                    borderRadius: BorderRadius.circular(16)),
                  child: Icon(uno.icon, size: 30, color: egOrange),
                ),
                const SizedBox(width: 16),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(uno.title(l10n),
                      style: TextStyle(color: egText, fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(uno.description(l10n),
                      style: TextStyle(color: egMuted, fontSize: 13, height: 1.4)),
                  ],
                )),
                Icon(Icons.chevron_right, color: egMuted),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _messageChats = FirebaseFirestore.instance
        .collection('directChats')
        .where('members', arrayContains: widget.uid)
        .snapshots();
    // Presence starts only while this signed-in screen is open.
    // Presence writes are refused by the published rules, so the tracker stays off
    // until the flag is enabled (see ProposedRulesFeatures).
    if (ProposedRulesFeatures.presence) {
      _presenceTracker = PresenceTracker(uid: widget.uid)..start();
    }
    // Started once here, after sign-in. Only the user's OWN profile is loaded;
    // groups and friends are loaded by their own pages from the user's memberships
    // and friendships, never as "everything in the database".
    BlocProvider.of<UserCubit>(context).loadUser(widget.uid);
    // Publishes (or removes) the user's public discovery entry so other people can
    // find them by name only when they allow it.
    _directorySync = UserDirectoryService(FirebaseFirestore.instance).startSync(widget.uid);
    BlocProvider.of<LocaleCubit>(context).loadForUser(widget.uid);
    _searchTextController.addListener(() {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _presenceTracker?.stop();
    _directorySync?.cancel();
    _searchTextController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        leading: IconButton(
          icon: Icon(Icons.settings_outlined),
          tooltip: AppLocalizations.of(context)!.accountTitle,
          onPressed: () => push(context: context, widget: AccountPage(uid: widget.uid)),
        ),
        title: _isSearch
            ? EgymtField(
                controller: _searchTextController,
                hint: AppLocalizations.of(context)!.searchHint,
                icon: Icons.search,
                autofocus: true,
              )
            : EgymtLogo(size: 30, showWordmark: true),
        actions: [
          _messageNotificationsButton(),
          IconButton(
            tooltip: _isSearch ? AppLocalizations.of(context)!.dcCloseSearch : AppLocalizations.of(context)!.searchHint,
            icon: Icon(_isSearch ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                if (_isSearch) _searchTextController.clear();
                _isSearch = !_isSearch;
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (!_isSearch)
            Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: CustomTabBar(
                index: _currentPageIndex,
                labels: [
                  AppLocalizations.of(context)!.groupsTab,
                  AppLocalizations.of(context)!.friendsTab,
                  AppLocalizations.of(context)!.gamesTab,
                ],
                tabClickListener: (index) {
                  setState(() {
                    _currentPageIndex = index;
                  });
                  _pageController.jumpToPage(index);
                },
              ),
            ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              onPageChanged: (index) {
                setState(() {
                  _currentPageIndex = index;
                });
              },
              itemCount: pages.length,
              itemBuilder: (_, index) => pages[index],
            ),
          ),
        ],
      ),
    );
  }
}
