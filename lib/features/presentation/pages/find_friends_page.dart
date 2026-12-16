import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/friends/firestore_friends_backend.dart';
import 'package:self_host_group_chat_app/features/data/friends/friend_service.dart';
import 'package:self_host_group_chat_app/features/data/friends/friends_logic.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/user_profile_navigation.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// User discovery: search people by name or by exact 8-digit user ID and send a
/// friend request. A person joins "My friends" only after accepting. Users who
/// hid themselves from discovery do not show up in name searches.
class FindFriendsPage extends StatefulWidget {
  final String uid;

  /// Injected by tests; built from Firestore in the app.
  final FriendService? service;

  const FindFriendsPage({Key? key, required this.uid, this.service}) : super(key: key);

  @override
  _FindFriendsPageState createState() => _FindFriendsPageState();
}

class _FindFriendsPageState extends State<FindFriendsPage> {
  late final FriendService _service;
  late final Stream<FriendRelations> _relations;
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  List<UserEntity> _results = <UserEntity>[];
  bool _searched = false;
  bool _searching = false;
  bool _failed = false;
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? FriendService(FirestoreFriendsBackend(FirebaseFirestore.instance));
    _relations = _service.watchRelations(widget.uid);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: 400), _search);
  }

  Future<void> _search() async {
    _debounce?.cancel();
    final text = _controller.text;
    final generation = ++_searchGeneration;
    if (UserSearchQuery.parse(text).isEmpty) {
      setState(() {
        _results = <UserEntity>[];
        _searched = false;
        _searching = false;
        _failed = false;
      });
      return;
    }
    setState(() {
      _searching = true;
      _failed = false;
    });
    try {
      final found = await _service.search(widget.uid, text);
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _results = found;
        _searched = true;
        _searching = false;
      });
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _results = <UserEntity>[];
        _searched = true;
        _searching = false;
        _failed = true;
      });
    }
  }

  Future<void> _act(Future<void> Function() action, {String? success}) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.errUnknown;
    try {
      await action();
      if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Widget _action(UserEntity user, FriendRelation relation) {
    final l10n = context.l10n;
    switch (relation) {
      case FriendRelation.friend:
        return Text(l10n.findFriendsAlready, style: TextStyle(color: egMuted));
      case FriendRelation.requestSent:
        return TextButton(
          onPressed: () => _act(() => _service.cancelRequest(widget.uid, user.uid)),
          child: Text(l10n.findFriendsRequested, style: TextStyle(color: egMuted)),
        );
      case FriendRelation.requestReceived:
        return TextButton(
          onPressed: () => _act(() => _service.acceptRequest(widget.uid, user.uid)),
          child: Text(l10n.friendsAccept, style: TextStyle(color: egOrange)),
        );
      case FriendRelation.self:
        return SizedBox.shrink();
      case FriendRelation.none:
        return TextButton(
          onPressed: () => _act(
            () => _service.sendRequest(widget.uid, user.uid),
            success: l10n.findFriendsRequestSent,
          ),
          child: Text(l10n.findFriendsAdd, style: TextStyle(color: egOrange)),
        );
    }
  }

  Widget _body() {
    final l10n = context.l10n;
    if (_searching) return EgymtLoading();
    if (_failed) return loadErrorView(l10n.findFriendsSearchFailed);
    if (!_searched) {
      return EgymtEmptyState(icon: Icons.person_search_outlined, message: l10n.findFriendsPrompt);
    }
    if (_results.isEmpty) {
      return EgymtEmptyState(icon: Icons.search_off, message: l10n.findFriendsNoResults);
    }
    return StreamBuilder<FriendRelations>(
      stream: _relations,
      builder: (context, snapshot) {
        final relations = snapshot.data ?? FriendRelations(myUid: widget.uid);
        return ListView.builder(
          itemCount: _results.length,
          itemBuilder: (_, index) {
            final user = _results[index];
            return Container(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: egBorder))),
              child: Row(
                children: [
                  GestureDetector(onTap: () => openUserProfile(context: context, profileUid: user.uid, currentUid: widget.uid), child: EgymtAvatar(imageUrl: user.profileUrl, avatarIndex: user.avatarIndex, cacheKey: user.uid)),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () => openUserProfile(context: context, profileUid: user.uid, currentUid: widget.uid),
                          child: Text(
                          user.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: egText, fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                        ),
                        if (user.publicId.isNotEmpty)
                          Text(
                            '${l10n.userIdLabel}: ${user.publicId}',
                            style: TextStyle(color: egMuted, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                  _action(user, relations.of(user.uid)),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.findFriendsTitle)),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _controller,
              onChanged: _onChanged,
              onSubmitted: (_) => _search(),
              textInputAction: TextInputAction.search,
              style: TextStyle(color: egText),
              decoration: InputDecoration(
                hintText: l10n.findFriendsHint,
                prefixIcon: Icon(Icons.search, color: egOrange),
                suffixIcon: _controller.text.isEmpty ? null : IconButton(
                  icon: Icon(Icons.close, color: egMuted),
                  onPressed: () { _controller.clear(); _searchGeneration++; setState(() { _results = []; _searched = false; _searching = false; _failed = false; }); },
                ),
                filled: true,
                fillColor: egSurface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: egBorder)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: egBorder)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: egOrange)),
              ),
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }
}
