import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/groups/firestore_groups_backend.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_lists.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_search.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_service.dart';
import 'package:self_host_group_chat_app/features/data/groups/groups_backend.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/group_public_info_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/join_by_invite_flow.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/discover_group_tile.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Group discovery: the only place where public groups the user has not joined
/// are listed. Private (invite-only) groups never appear; they are reached with an
/// invite code. Opening a group shows its public information and lets the user
/// send a join request.
class DiscoverGroupsPage extends StatefulWidget {
  final String uid;

  /// Injected by tests. In the app both are built from Firestore.
  final GroupService? service;
  final GroupsBackend? backend;

  const DiscoverGroupsPage({Key? key, required this.uid, this.service, this.backend})
      : super(key: key);

  @override
  _DiscoverGroupsPageState createState() => _DiscoverGroupsPageState();
}

class _DiscoverGroupsPageState extends State<DiscoverGroupsPage> {
  static const int _pageSize = 60;

  late final GroupsBackend _backend;
  late final GroupService _service;
  final TextEditingController _searchController = TextEditingController();
  late Stream<List<GroupEntity>> _groups;
  int _limit = _pageSize;
  String? _category;
  bool _lookingUp = false;

  @override
  void initState() {
    super.initState();
    _backend = widget.backend ??
        widget.service?.backend ??
        FirestoreGroupsBackend(FirebaseFirestore.instance);
    _service = widget.service ?? GroupService(_backend);
    _groups = _service.watchDiscoverableGroups(widget.uid, limit: _limit);
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showMore() {
    setState(() {
      _limit += _pageSize;
      _groups = _service.watchDiscoverableGroups(widget.uid, limit: _limit);
    });
  }

  void _openInfo(GroupEntity group) {
    push(
      context: context,
      widget: GroupPublicInfoPage(group: group, uid: widget.uid, backend: _backend),
    );
  }

  Future<void> _lookUpById() async {
    if (_lookingUp) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _lookingUp = true);
    try {
      final group = await _service.findGroupById(_searchController.text, widget.uid);
      if (!mounted) return;
      if (group == null) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.discoverIdNotFound)));
      } else {
        _openInfo(group);
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.discoverLoadFailed)));
    } finally {
      if (mounted) setState(() => _lookingUp = false);
    }
  }

  Widget _categoryChips() {
    final l10n = context.l10n;
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 12),
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: ChoiceChip(
              label: Text(l10n.discoverAllCategories),
              selected: _category == null,
              onSelected: (_) => setState(() => _category = null),
            ),
          ),
          for (final id in GroupCategories.all)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: ChoiceChip(
                label: Text(groupCategoryLabel(l10n, id)),
                selected: _category == id,
                onSelected: (_) => setState(() => _category = _category == id ? null : id),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final query = _searchController.text;
    final idQuery = query.trim();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.discoverTitle),
        actions: [
          IconButton(
            tooltip: l10n.groupsJoinByInvite,
            icon: Icon(Icons.vpn_key_outlined),
            onPressed: () =>
                joinGroupByInvite(context, backend: _backend, uid: widget.uid),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: EgymtField(
              controller: _searchController,
              hint: l10n.discoverSearchHint,
              icon: Icons.search,
            ),
          ),
          _categoryChips(),
          Expanded(
            child: StreamBuilder<List<GroupEntity>>(
              stream: _groups,
              builder: (context, snapshot) {
                if (snapshot.hasError) return loadErrorView(l10n.discoverLoadFailed);
                if (!snapshot.hasData) return EgymtLoading();
                final all = snapshot.data!;
                final filtered =
                    GroupSearch.filterForDiscovery(all, query, category: _category);
                // A group identifier that is not in the loaded page can still be
                // looked up directly.
                final canLookUp = idQuery.isNotEmpty &&
                    !idQuery.contains(RegExp(r'\s')) &&
                    idQuery.length >= 8 &&
                    !filtered.any((group) => group.groupId == idQuery);
                if (filtered.isEmpty && !canLookUp) {
                  return EgymtEmptyState(
                    icon: Icons.travel_explore,
                    message: query.trim().isEmpty && _category == null
                        ? l10n.discoverEmpty
                        : l10n.discoverEmptySearch,
                  );
                }
                final extraRows = (canLookUp ? 1 : 0) + (all.length >= _limit ? 1 : 0);
                return ListView.builder(
                  padding: EdgeInsets.only(bottom: 24),
                  itemCount: filtered.length + extraRows,
                  itemBuilder: (_, index) {
                    if (index < filtered.length) {
                      final group = filtered[index];
                      return DiscoverGroupTile(group: group, onTap: () => _openInfo(group));
                    }
                    final extra = index - filtered.length;
                    if (canLookUp && extra == 0) {
                      return ListTile(
                        leading: Icon(Icons.search, color: egOrange),
                        title: Text(l10n.discoverLookUpById(idQuery),
                            style: TextStyle(color: egText)),
                        trailing: _lookingUp
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : null,
                        onTap: _lookUpById,
                      );
                    }
                    return Padding(
                      padding: EdgeInsets.all(16),
                      child: OutlinedButton(
                        onPressed: _showMore,
                        child: Text(l10n.discoverShowMore),
                      ),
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
