import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/groups/firestore_groups_backend.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_search.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_service.dart';
import 'package:self_host_group_chat_app/features/data/groups/groups_backend.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/single_chat_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/discover_groups_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/group_owner_actions.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/join_by_invite_flow.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/managed_groups_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/single_item_group_widget.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';
import 'package:self_host_group_chat_app/page_const.dart';

/// "My groups": ONLY the groups the signed-in user is a member of.
///
/// - Creating a group, or being approved/invited into one, adds it here
///   (membership), and leaving or being removed takes it off.
/// - Public groups of other people never show up here; they are found in
///   [DiscoverGroupsPage], which is opened from this page.
/// - Groups the user owns are managed from [ManagedGroupsPage].
class GroupsPage extends StatefulWidget {
  final String uid;
  final String? query;

  /// Injected by tests; built from Firestore in the app.
  final GroupService? service;

  const GroupsPage({Key? key, required this.uid, this.query, this.service}) : super(key: key);

  @override
  _GroupsPageState createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  late final GroupService _service;
  late final Stream<List<GroupEntity>> _groups;
  late final Stream<List<HiddenGroup>> _hidden;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _pinSubscription;
  Set<String> _pinnedGroupIds = <String>{};
  bool _actionsExpanded = true;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? GroupService(FirestoreGroupsBackend(FirebaseFirestore.instance));
    _groups = _service.watchMyGroups(widget.uid);
    _hidden = _service.watchHiddenGroups(widget.uid);
    // Firebase-backed profile listeners are unnecessary when a fake
    // backend is injected by widget tests.
    if (widget.service == null) {
      _pinSubscription = FirebaseFirestore.instance.collection('users').doc(widget.uid)
          .snapshots().listen((doc) {
        final raw = doc.data()?['pinnedGroupIds'];
        final ids = raw is List ? raw.whereType<String>().toSet() : <String>{};
        if (mounted) setState(() => _pinnedGroupIds = ids);
      });
    }
    // Very old groups may lack the owner's own membership record. Adding it keeps
    // those groups in the owner's list; it never changes or removes anything.
    _service.restoreOwnerMemberships(widget.uid);
  }

  @override
  void dispose() {
    _pinSubscription?.cancel();
    super.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _open(GroupEntity group) {
    final name = currentUserName(context, widget.uid);
    Navigator.of(context).pushNamed(
      PageConst.singleChatPage,
      arguments: SingleChatEntity(
        username: name.isEmpty ? context.l10n.meFallbackName : name,
        groupId: group.groupId,
        groupName: group.groupName,
        uid: widget.uid,
      ),
    );
  }

  Future<void> _togglePinned(GroupEntity group) async {
    final pin = !_pinnedGroupIds.contains(group.groupId);
    try {
      await FirebaseFirestore.instance.collection('users').doc(widget.uid).update({
        'pinnedGroupIds': pin
            ? FieldValue.arrayUnion([group.groupId])
            : FieldValue.arrayRemove([group.groupId]),
      });
      _message(Localizations.localeOf(context).languageCode == 'ar'
          ? (pin ? 'تم تثبيت المجموعة' : 'تم إلغاء تثبيت المجموعة')
          : (pin ? 'Group pinned' : 'Group unpinned'));
    } catch (_) {
      _message(context.l10n.groupsLoadFailed);
    }
  }

  Future<void> _hide(GroupEntity group) async {
    final l10n = context.l10n;
    try {
      await _service.hideGroup(widget.uid, group);
      _message(l10n.groupHidden);
    } catch (_) {
      _message(l10n.groupsLoadFailed);
    }
  }

  Future<void> _unhide(String groupId) async {
    final l10n = context.l10n;
    try {
      await _service.unhideGroup(widget.uid, groupId);
      _message(l10n.groupUnhidden);
    } catch (_) {
      _message(l10n.groupsLoadFailed);
    }
  }

  /// A member leaves after a confirmation. An owner is first offered the two safe
  /// ways out (hand the group over, or delete it); the list updates by itself
  /// because membership changes.
  Future<void> _leave(GroupEntity group) async {
    if (group.uid == widget.uid) {
      await ownerLeaveFlow(context, _service, group, widget.uid);
    } else {
      await leaveGroupFlow(context, _service, group, widget.uid);
    }
  }

  void _showHiddenGroups() {
    final l10n = context.l10n;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.groupsHiddenTitle),
        content: SizedBox(
          width: double.maxFinite,
          height: 300,
          child: StreamBuilder<List<HiddenGroup>>(
            stream: _hidden,
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text(l10n.groupsLoadFailed);
              if (!snapshot.hasData) return SizedBox(height: 60, child: EgymtLoading());
              final hidden = snapshot.data!;
              if (hidden.isEmpty) return Text(l10n.groupsHiddenEmpty);
              return ListView(
                shrinkWrap: true,
                children: hidden
                    .map((group) => ListTile(
                          title: Text(group.groupName),
                          trailing: TextButton(
                            onPressed: () => _unhide(group.groupId),
                            child: Text(l10n.groupUnhideAction),
                          ),
                        ))
                    .toList(),
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l10n.cancel)),
        ],
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: egCharcoal,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: egBorder),
        ),
        child: Row(
          children: [
            Icon(icon, color: egOrange, size: 22),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: egText, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions() {
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.center,
            child: IconButton(
              tooltip: _actionsExpanded
                  ? (Localizations.localeOf(context).languageCode == 'ar'
                      ? 'إخفاء الخيارات'
                      : 'Hide options')
                  : (Localizations.localeOf(context).languageCode == 'ar'
                      ? 'إظهار الخيارات'
                      : 'Show options'),
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _actionsExpanded = !_actionsExpanded),
              icon: AnimatedRotation(
                turns: _actionsExpanded ? 0 : 0.5,
                duration: Duration(milliseconds: 220),
                child: Icon(Icons.keyboard_arrow_up_rounded, color: egText, size: 28),
              ),
            ),
          ),
          AnimatedSize(
            duration: Duration(milliseconds: 220),
            curve: Curves.easeInOut,
            child: _actionsExpanded
                ? GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 2.65,
                    children: [
          _actionTile(
            icon: Icons.travel_explore,
            title: l10n.groupsDiscoverAction,
            onTap: () => push(
              context: context,
              widget: DiscoverGroupsPage(uid: widget.uid, service: _service),
            ),
          ),
          _actionTile(
            icon: Icons.admin_panel_settings_outlined,
            title: l10n.groupsManagedAction,
            onTap: () => push(
              context: context,
              widget: ManagedGroupsPage(uid: widget.uid, service: _service),
            ),
          ),
          _actionTile(
            icon: Icons.vpn_key_outlined,
            title: l10n.groupsJoinByInvite,
            onTap: () => joinGroupByInvite(
              context,
              backend: _service.backend,
              uid: widget.uid,
            ),
          ),
          StreamBuilder<List<HiddenGroup>>(
            stream: _hidden,
            builder: (context, snapshot) {
              final count = snapshot.data?.length ?? 0;
              return _actionTile(
                icon: Icons.visibility_off_outlined,
                title: '${l10n.groupsHiddenTitle} ($count)',
                onTap: _showHiddenGroups,
              );
            },
          ),
                    ],
                  )
                : SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final searchText = widget.query ?? '';
    return Scaffold(
      backgroundColor: egBlack,
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.createGroupTooltip,
        onPressed: () {
          Navigator.pushNamed(context, PageConst.createGroupPage, arguments: widget.uid);
        },
        child: Icon(Icons.group_add),
      ),
      body: StreamBuilder<List<GroupEntity>>(
        stream: _groups,
        builder: (context, snapshot) {
          if (snapshot.hasError) return loadErrorView(l10n.groupsLoadFailed);
          if (!snapshot.hasData) return EgymtLoading();
          final filteredGroups = GroupSearch.filter(snapshot.data!, searchText);
          final groups = <GroupEntity>[
            ...filteredGroups.where((group) => _pinnedGroupIds.contains(group.groupId)),
            ...filteredGroups.where((group) => !_pinnedGroupIds.contains(group.groupId)),
          ];
          if (groups.isEmpty) {
            return Column(
              children: [
                _actions(),
                Expanded(
                  child: EgymtEmptyState(
                    icon: Icons.groups_outlined,
                    message: searchText.trim().isEmpty ? l10n.groupsEmpty : l10n.groupsEmptySearch,
                  ),
                ),
              ],
            );
          }
          return ListView.builder(
            padding: EdgeInsets.only(top: 4, bottom: 96),
            itemCount: groups.length + 1,
            itemBuilder: (_, index) {
              if (index == 0) return _actions();
              final group = groups[index - 1];
              return SingleItemGroupWidget(
                group: group,
                onTap: () => _open(group),
                onHide: () => _hide(group),
                onLeave: () => _leave(group),
                isPinned: _pinnedGroupIds.contains(group.groupId),
                onPin: () => _togglePinned(group),
              );
            },
          );
        },
      ),
    );
  }
}
