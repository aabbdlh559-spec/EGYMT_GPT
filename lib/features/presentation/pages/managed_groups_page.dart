import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/groups/firestore_groups_backend.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_service.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/group_management_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';
import 'package:self_host_group_chat_app/page_const.dart';

/// "Groups I manage": the groups the user created and owns, kept apart from the
/// groups they merely belong to. Each opens the group management page, where
/// the owner can edit the group, review join requests, invite people, transfer
/// ownership and leave, or delete the group (after a confirmation).
class ManagedGroupsPage extends StatefulWidget {
  final String uid;

  /// Injected by tests; built from Firestore in the app.
  final GroupService? service;

  const ManagedGroupsPage({Key? key, required this.uid, this.service}) : super(key: key);

  @override
  _ManagedGroupsPageState createState() => _ManagedGroupsPageState();
}

class _ManagedGroupsPageState extends State<ManagedGroupsPage> {
  late final Stream<List<GroupEntity>> _groups;

  @override
  void initState() {
    super.initState();
    final service =
        widget.service ?? GroupService(FirestoreGroupsBackend(FirebaseFirestore.instance));
    _groups = service.watchManagedGroups(widget.uid);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.groupsManagedAction)),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.createGroupTooltip,
        onPressed: () =>
            Navigator.pushNamed(context, PageConst.createGroupPage, arguments: widget.uid),
        child: Icon(Icons.group_add),
      ),
      body: StreamBuilder<List<GroupEntity>>(
        stream: _groups,
        builder: (context, snapshot) {
          if (snapshot.hasError) return loadErrorView(l10n.groupsLoadFailed);
          if (!snapshot.hasData) return EgymtLoading();
          final groups = snapshot.data!;
          if (groups.isEmpty) {
            return EgymtEmptyState(icon: Icons.admin_panel_settings_outlined, message: l10n.managedEmpty);
          }
          return ListView.builder(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: groups.length,
            itemBuilder: (_, index) {
              final group = groups[index];
              return Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: EgymtCard(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: InkWell(
                    onTap: () => push(
                      context: context,
                      widget: GroupManagementPage(groupId: group.groupId, currentUid: widget.uid),
                    ),
                    child: Row(
                      children: [
                        EgymtAvatar(imageUrl: group.groupProfileImage),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                group.groupName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: egText, fontSize: 16, fontWeight: FontWeight.w700),
                              ),
                              SizedBox(height: 3),
                              Text(
                                group.joinMode == 'inviteOnly'
                                    ? l10n.createGroupJoinModeInvite
                                    : l10n.createGroupJoinModeApproval,
                                style: TextStyle(color: egMuted, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.settings_outlined, color: egOrange),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
