import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/friends/firestore_friends_backend.dart';
import 'package:self_host_group_chat_app/features/data/friends/friend_service.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_logic.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/user_model.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_service.dart';
import 'package:self_host_group_chat_app/features/data/rules/proposed_rules_features.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/direct_chat_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/find_friends_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/user_profile_navigation.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Unified chats/friends list: search stays fixed, chats are ordered by latest
/// activity (with pinned chats first), and friends without chats follow alphabetically.
class FriendsPage extends StatefulWidget {
  final String uid;
  final String? query;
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
  late final Stream<QuerySnapshot<Map<String, dynamic>>>? _directChats;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>>? _myProfile;
  final Map<String, Future<UserEntity?>> _profileCache = {};

  @override
  void initState() {
    super.initState();
    _searchText = widget.query ?? '';
    _searchController.text = _searchText;
    _service = widget.service ?? FriendService(FirestoreFriendsBackend(FirebaseFirestore.instance));
    _friends = _service.watchFriends(widget.uid);
    _requests = _service.watchIncomingSenders(widget.uid);
    _presence = widget.service != null || !ProposedRulesFeatures.presence
        ? Stream.value(const {})
        : PresenceRepository().watchAll();
    if (widget.service == null) {
      _directChats = FirebaseFirestore.instance.collection('directChats')
          .where('members', arrayContains: widget.uid).snapshots();
      _myProfile = FirebaseFirestore.instance.collection('users').doc(widget.uid).snapshots();
    }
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
    try {
      await action();
      if (success != null) _message(success);
    } catch (_) {
      _message(context.l10n.errUnknown);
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
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.friendsRemove, style: TextStyle(color: egError))),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _run(() => _service.removeFriend(widget.uid, friend.uid), success: l10n.friendsRemoved);
    }
  }

  Future<void> _togglePin(String otherUid, bool pinned) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(widget.uid).update({
        'pinnedChatUids': pinned ? FieldValue.arrayRemove([otherUid]) : FieldValue.arrayUnion([otherUid]),
      });
      _message(pinned ? context.l10n.friendsUnpinned : context.l10n.friendsPinned);
    } catch (_) {
      _message(context.l10n.chatActionFailed);
    }
  }

  Future<UserEntity?> _loadProfile(String uid) {
    return _profileCache.putIfAbsent(uid, () async {
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      return doc.exists ? UserModel.fromSnapshot(doc) : null;
    });
  }

  Widget _requestsCard(List<UserEntity> senders) {
    final l10n = context.l10n;
    if (senders.isEmpty) return SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: EgymtCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          EgymtSectionTitle(l10n.friendsRequestsTitle(senders.length)),
          for (final sender in senders)
            Padding(padding: EdgeInsets.only(top: 10), child: Row(children: [
              GestureDetector(onTap: () => openUserProfile(context: context, profileUid: sender.uid, currentUid: widget.uid),
                child: EgymtAvatar(imageUrl: sender.profileUrl, avatarIndex: sender.avatarIndex, cacheKey: sender.uid, size: 40)),
              SizedBox(width: 10),
              Expanded(child: GestureDetector(
                onTap: () => openUserProfile(context: context, profileUid: sender.uid, currentUid: widget.uid),
                child: Text(sender.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: egText, fontWeight: FontWeight.w600)))),
              TextButton(onPressed: () => _run(() => _service.declineRequest(widget.uid, sender.uid),
                success: l10n.friendsDecline), child: Text(l10n.friendsDecline, style: TextStyle(color: egError))),
              TextButton(onPressed: () => _run(() => _service.acceptRequest(widget.uid, sender.uid),
                success: l10n.friendsAccept), child: Text(l10n.friendsAccept, style: TextStyle(color: egOrange))),
            ])),
        ]),
      ),
    );
  }

  Widget _searchBar() {
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _searchText = value),
        style: TextStyle(color: egText),
        decoration: InputDecoration(
          hintText: l10n.findFriendsHint,
          prefixIcon: Icon(Icons.search, color: egOrange),
          suffixIcon: _searchText.isEmpty ? null : IconButton(icon: Icon(Icons.close, color: egMuted),
            onPressed: () { _searchController.clear(); setState(() => _searchText = ''); }),
          filled: true, fillColor: egSurface, contentPadding: EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: egBorder)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: egBorder)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: egOrange)),
        ),
      ),
    );
  }

  void _openChat(UserEntity user) {
    final l10n = context.l10n;
    final myName = currentUserName(context, widget.uid);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => DirectChatPage(
      myUid: widget.uid, myName: myName.isEmpty ? l10n.meFallbackName : myName,
      otherUid: user.uid, otherName: user.name,
    )));
  }

  Widget _buildInjectedFriendsView(String query) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: egBlack,
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.friendsFindAction,
        onPressed: () => push(context: context, widget: FindFriendsPage(uid: widget.uid, service: _service)),
        child: Icon(Icons.person_add_alt_1),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: Column(
        children: [
          _searchBar(),
          if (!ProposedRulesFeatures.directChat)
            Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(l10n.usersChatUnavailable, style: TextStyle(color: egMuted, fontSize: 12)),
            ),
          Expanded(
            child: StreamBuilder<List<UserEntity>>(
              stream: _requests,
              builder: (context, requestSnap) {
                final senders = requestSnap.data ?? <UserEntity>[];
                return StreamBuilder<List<UserEntity>>(
                  stream: _friends,
                  builder: (context, friendSnap) {
                    if (friendSnap.hasError) return loadErrorView(l10n.friendsLoadFailed);
                    if (!friendSnap.hasData) return EgymtLoading();
                    final friends = FriendLists.filter(friendSnap.data!, query);
                    return StreamBuilder<Map<String, PresenceData>>(
                      stream: _presence,
                      builder: (context, presenceSnap) {
                        if (friends.isEmpty && senders.isEmpty) {
                          return EgymtEmptyState(
                            icon: query.trim().isEmpty ? Icons.people_outline : Icons.search_off,
                            message: query.trim().isEmpty ? l10n.friendsEmpty : l10n.friendsEmptySearch,
                          );
                        }
                        return ListView(
                          padding: EdgeInsets.only(bottom: 90),
                          children: [
                            _requestsCard(senders),
                            for (final friend in friends)
                              _chatTile(friend, const <String, dynamic>{}, <String>{},
                                  presenceSnap.data, isFriend: true),
                          ],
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final query = _searchText;
    if (widget.service != null) return _buildInjectedFriendsView(query);
    return Scaffold(
      backgroundColor: egBlack,
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.friendsFindAction,
        onPressed: () => push(context: context, widget: FindFriendsPage(uid: widget.uid, service: _service)),
        child: Icon(Icons.person_add_alt_1),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: Column(children: [
        _searchBar(),
        if (!ProposedRulesFeatures.directChat)
          Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(l10n.usersChatUnavailable, style: TextStyle(color: egMuted, fontSize: 12)),
          ),
        Expanded(child: StreamBuilder<List<UserEntity>>(
          stream: _requests,
          builder: (context, requestSnap) {
            final senders = requestSnap.data ?? <UserEntity>[];
            return StreamBuilder<List<UserEntity>>(
              stream: _friends,
              builder: (context, friendSnap) {
                if (friendSnap.hasError) return loadErrorView(l10n.friendsLoadFailed);
                if (!friendSnap.hasData) return EgymtLoading();
                
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _directChats!,
                  builder: (context, chatsSnap) {
                    if (chatsSnap.hasError) return loadErrorView(l10n.friendsLoadFailed);
                    final chatDocs = chatsSnap.data?.docs ?? [];
                    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                      stream: _myProfile!,
                      builder: (context, profileSnap) {
                        final rawPins = profileSnap.data?.data()?['pinnedChatUids'];
                        final pinned = rawPins is List ? rawPins.whereType<String>().toSet() : <String>{};
                        final friendById = {for (final f in friendSnap.data!) f.uid: f};
                        final lastById = <String, Map<String, dynamic>>{};
                        final chatIds = <String>[];
                        for (final doc in chatDocs) {
                          final members = doc.data()['members'];
                          if (members is! List) continue;
                          final other = members.whereType<String>().firstWhere((id) => id != widget.uid, orElse: () => '');
                          if (other.isEmpty) continue;
                          lastById[other] = doc.data();
                          if (!chatIds.contains(other)) chatIds.add(other);
                        }
                        final ids = <String>{...friendById.keys, ...chatIds};
                        final sortedIds = ids.toList()
                          ..sort((a, b) {
                            final ap = pinned.contains(a) && lastById.containsKey(a);
                            final bp = pinned.contains(b) && lastById.containsKey(b);
                            if (ap != bp) return ap ? -1 : 1;
                            final at = lastById[a]?['lastTime'];
                            final bt = lastById[b]?['lastTime'];
                            if (at is Timestamp && bt is Timestamp) return bt.compareTo(at);
                            if (at is Timestamp) return -1;
                            if (bt is Timestamp) return 1;
                            return (friendById[a]?.name ?? '').toLowerCase().compareTo((friendById[b]?.name ?? '').toLowerCase());
                          });
                        final unknownIds = chatIds.where((id) => !friendById.containsKey(id)).toList();
                        return FutureBuilder<List<UserEntity?>>(
                          future: Future.wait(unknownIds.map(_loadProfile)),
                          builder: (context, profilesSnap) {
                            final userById = <String, UserEntity>{...friendById};
                            for (final profile in profilesSnap.data ?? <UserEntity?>[]) {
                              if (profile != null) userById[profile.uid] = profile;
                            }
                            final q = query.trim().toLowerCase();
                            final filteredIds = sortedIds.where((id) {
                              final user = userById[id];
                              return q.isEmpty || (user != null &&
                                (user.name.toLowerCase().contains(q) || user.publicId.contains(q)));
                            }).toList();
                            return StreamBuilder<Map<String, PresenceData>>(
                              stream: _presence,
                              builder: (context, presenceSnap) {
                                return ListView.builder(
                                  padding: EdgeInsets.only(top: 4, bottom: 90),
                                  itemCount: filteredIds.isEmpty ? 1 : filteredIds.length + 1,
                                  itemBuilder: (context, index) {
                                    if (index == 0) {
                                      if (filteredIds.isEmpty) {
                                        return EgymtEmptyState(
                                          icon: query.trim().isEmpty ? Icons.people_outline : Icons.search_off,
                                          message: query.trim().isEmpty ? l10n.friendsEmpty : l10n.friendsEmptySearch,
                                        );
                                      }
                                      return _requestsCard(senders);
                                    }
                                    final id = filteredIds[index - 1];
                                    final user = userById[id];
                                    if (user == null) return SizedBox.shrink();
                                    return _chatTile(user, lastById[id] ?? {}, pinned, presenceSnap.data,
                                      isFriend: friendById.containsKey(id));
                                  },
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        )),
      ]),
    );
  }

  Widget _chatTile(UserEntity user, Map<String, dynamic> chat, Set<String> pinned,
      Map<String, PresenceData>? presence, {required bool isFriend}) {
    final lastMessage = chat['lastMessage'] is String ? chat['lastMessage'] as String : '';
    final pin = pinned.contains(user.uid) && chat.isNotEmpty;
    final subtitle = lastMessage.isNotEmpty ? lastMessage : (user.customStatus.isEmpty ? context.l10n.userDefaultStatus : user.customStatus);
    return ListTile(
      leading: GestureDetector(
        onTap: () => openUserProfile(context: context, profileUid: user.uid, currentUid: widget.uid),
        child: EgymtAvatar(imageUrl: user.profileUrl, avatarIndex: user.avatarIndex, cacheKey: user.uid, size: 48),
      ),
      title: Text(user.name, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(color: egText, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(color: egMuted)),
      onTap: ProposedRulesFeatures.directChat ? () => _openChat(user) : null,
      trailing: PopupMenuButton<String>(
        onSelected: (value) {
          if (value == 'pin' || value == 'unpin') _togglePin(user.uid, value == 'unpin');
          if (value == 'remove') _confirmRemove(user);
        },
        itemBuilder: (_) => [
          if (chat.isNotEmpty) PopupMenuItem(value: pin ? 'unpin' : 'pin',
            child: Text(pin ? context.l10n.dcUnpin : context.l10n.dcPin)),
          if (isFriend) PopupMenuItem(value: 'remove', child: Text(context.l10n.friendsRemove)),
        ],
      ),
    );
  }
}
