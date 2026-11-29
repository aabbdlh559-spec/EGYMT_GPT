import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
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
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _messageChats;
  StreamSubscription<UserEntity?>? _directorySync;
  TextEditingController _searchTextController = TextEditingController();
  PageController _pageController = PageController(initialPage: 0);

  List<Widget> get pages => [
        GroupsPage(uid: widget.uid, query: _searchTextController.text),
        FriendsPage(uid: widget.uid, query: _searchTextController.text),
        _gamesComingSoonPage(),
      ];

  int _currentPageIndex = 0;
  bool _isSearch = false;

  Widget _messageNotificationsButton() {
    final isArabic = context.watch<LocaleCubit>().state.languageCode == 'ar';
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
          tooltip: isArabic ? 'الإشعارات' : 'Notifications',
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

  Widget _gamesComingSoonPage() {
    final isArabic = context.watch<LocaleCubit>().state.languageCode == 'ar';
    return Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: EgymtCard(
          padding: EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sports_esports_outlined, size: 56, color: egOrange),
              SizedBox(height: 18),
              Text(
                isArabic ? 'الألعاب' : 'Games',
                style: TextStyle(color: egText, fontSize: 22, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 12),
              Text(
                isArabic ? 'ستتوفر في التحديث الجديد' : 'Coming in the next update',
                textAlign: TextAlign.center,
                style: TextStyle(color: egMuted, fontSize: 15, height: 1.5),
              ),
            ],
          ),
        ),
      ),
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
                  context.watch<LocaleCubit>().state.languageCode == 'ar' ? 'الألعاب' : 'Games',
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
