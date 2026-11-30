import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/friends/firestore_friends_backend.dart';
import 'package:self_host_group_chat_app/features/data/friends/friend_service.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_logic.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_service.dart';
import 'package:self_host_group_chat_app/features/data/rules/proposed_rules_features.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/direct_chat_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/find_friends_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/single_item_user_widget.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/user_profile_navigation.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/recent_direct_chats_section.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// "My friends": ONLY people with an accepted friendship. It never lists the
/// other users of the app; new people are found in "Find friends". Friend requests
/// sent to the user appear at the top until they are accepted or declined.
class FriendsPage extends StatefulWidget {
  final String uid;
  final String? query;

  /// Injected by tests; built from Firestore in the app.
  final FriendService? service;

  const FriendsPage({Key? key, required this.uid, this.query, this.service}) : super(key: key);

  @override
  _FriendsPageState createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchText = '';
  late final FriendService _service;
  late final Stream<List<UserEntity>> _friends;
  late final Stream<List<UserEntity>> _requests;
  late final Stream<Map<String, PresenceData>> _presence;

  @override
  void initState() {
    super.initState();
    _searchText = widget.query ?? '';
    _searchController.text = _searchText;
    _service = widget.service ?? FriendService(FirestoreFriendsBackend(FirebaseFirestore.instance));
    _friends = _service.watchFriends(widget.uid);
    _requests = _service.watchIncomingSenders(widget.uid);
    _presence = ProposedRulesFeatures.presence
        ? PresenceRepository().watchAll()
        : Stream<Map<String, PresenceData>>.value(const {});
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    final failed = context.l10n.errUnknown;
    try {
      await action();
      if (success != null) _message(success);
    } catch (_) {
      _message(failed);
    }
  }

  Future<void> _confirmRemove(UserEntity friend) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.friendsRemoveTitle(friend.name)),
        content: Text(l10n.friendsRemoveBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false), child: Text(l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.friendsRemove, style: TextStyle(color: egError)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() => _service.removeFriend(widget.uid, friend.uid), success: l10n.friendsRemoved);
  }

  Widget _requestsCard(List<UserEntity> senders) {
    final l10n = context.l10n;
    if (senders.isEmpty) return SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: EgymtCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EgymtSectionTitle(l10n.friendsRequestsTitle(senders.length)),
            for (final sender in senders)
              Padding(
                padding: EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => openUserProfile(context: context, profileUid: sender.uid, currentUid: widget.uid),
                      child: EgymtAvatar(imageUrl: sender.profileUrl, avatarIndex: sender.avatarIndex, size: 40),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => openUserProfile(context: context, profileUid: sender.uid, currentUid: widget.uid),
                        child: Text(
                        sender.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: egText, fontWeight: FontWeight.w600),
                      ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          _run(() => _service.declineRequest(widget.uid, sender.uid)),
                      child: Text(l10n.friendsDecline, style: TextStyle(color: egError)),
                    ),
                    TextButton(
                      onPressed: () =>
                          _run(() => _service.acceptRequest(widget.uid, sender.uid)),
                      child: Text(l10n.friendsAccept, style: TextStyle(color: egOrange)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(List<UserEntity> senders) {
    final l10n = context.l10n;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _searchText = value),
                  style: TextStyle(color: egText),
                  decoration: InputDecoration(
                    hintText: l10n.findFriendsHint,
                    prefixIcon: Icon(Icons.search, color: egOrange),
                    suffixIcon: _searchText.isEmpty ? null : IconButton(
                      icon: Icon(Icons.close, color: egMuted),
                      onPressed: () { _searchController.clear(); setState(() => _searchText = ''); },
                    ),
                    filled: true,
                    fillColor: egSurface,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: egBorder)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: egBorder)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: egOrange)),
                  ),
                ),
              ),
              SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () => push(context: context, widget: FindFriendsPage(uid: widget.uid, service: _service)),
                icon: Icon(Icons.person_add_alt_1_outlined),
                label: Text(l10n.friendsFindAction),
              ),
            ],
          ),
        ),
        _requestsCard(senders),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final searchText = _searchText;
    final chatEnabled = ProposedRulesFeatures.directChat;
    return Scaffold(
      backgroundColor: egBlack,
      body: Column(
        children: [
          if (widget.service == null) RecentDirectChatsSection(uid: widget.uid),
          Expanded(
            child: StreamBuilder<List<UserEntity>>(
        stream: _requests,
        builder: (context, requestSnap) {
          final senders = requestSnap.data ?? <UserEntity>[];
          return StreamBuilder<List<UserEntity>>(
            stream: _friends,
            builder: (context, friendSnap) {
              if (friendSnap.hasError) {
                return Column(
                  children: [
                    _header(senders),
                    Expanded(child: loadErrorView(l10n.friendsLoadFailed)),
                  ],
                );
              }
              if (!friendSnap.hasData) {
                return Column(
                  children: [
                    _header(senders),
                    Expanded(child: EgymtLoading()),
                  ],
                );
              }
              final friends = FriendLists.filter(friendSnap.data!, searchText);
              if (friends.isEmpty) {
                return Column(
                  children: [
                    _header(senders),
                    Expanded(
                      child: EgymtEmptyState(
                        icon: Icons.people_outline,
                        message: searchText.trim().isEmpty ? l10n.friendsEmpty : l10n.friendsEmptySearch,
                      ),
                    ),
                  ],
                );
              }
              return StreamBuilder<Map<String, PresenceData>>(
                stream: _presence,
                builder: (context, presenceSnap) {
                  final noteRows = chatEnabled ? 0 : 1;
                  return ListView.builder(
                    padding: EdgeInsets.only(top: 4, bottom: 16),
                    itemCount: friends.length + 1 + noteRows,
                    itemBuilder: (_, rawIndex) {
                      if (rawIndex == 0) return _header(senders);
                      if (!chatEnabled && rawIndex == 1) {
                        return Padding(
                          padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                          child: EgymtCard(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.lock_outline, color: egMuted, size: 20),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    l10n.usersChatUnavailable,
                                    style: TextStyle(color: egMuted, height: 1.5, fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      final friend = friends[rawIndex - 1 - noteRows];
                      return SingleItemStoriesStatusWidget(
                        user: friend,
                        showPresence: ProposedRulesFeatures.presence,
                        presence: presenceSnap.data?[friend.uid],
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'remove') _confirmRemove(friend);
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'remove', child: Text(l10n.friendsRemove)),
                          ],
                        ),
                        onProfileTap: () => openUserProfile(context: context, profileUid: friend.uid, currentUid: widget.uid),
                        onTap: !chatEnabled
                            ? null
                            : () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => DirectChatPage(
                                      myUid: widget.uid,
                                      myName: currentUserName(context, widget.uid).isEmpty
                                          ? l10n.meFallbackName
                                          : currentUserName(context, widget.uid),
                                      otherUid: friend.uid,
                                      otherName: friend.name,
                                    ),
                                  ),
                                ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
            ),
          ),
        ],
      ),
    );
  }
}
