import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/group_model.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

class SuperAdminPage extends StatelessWidget {
  final String currentUid;
  const SuperAdminPage({Key? key, required this.currentUid}) : super(key: key);

  FirebaseFirestore get db => FirebaseFirestore.instance;

  Future<void> audit(String action, String groupId) => db.collection('adminAudit').add({
    'actorUid': currentUid,
    'action': action,
    'groupId': groupId,
    'createdAt': FieldValue.serverTimestamp(),
  });

  Future<void> join(GroupEntity group) async {
    final ref = db.collection('groupChatChannel').doc(group.groupId)
        .collection('members').doc(currentUid);
    await db.runTransaction((tx) async {
      final existing = await tx.get(ref);
      if (!existing.exists) {
        tx.set(ref, {'uid': currentUid, 'role': 'member', 'joinedAt': FieldValue.serverTimestamp()});
      }
    });
    await audit('admin_joined_group', group.groupId);
  }

  Future<void> setDisabled(GroupEntity group, bool disabled) async {
    await db.collection('groups').doc(group.groupId).update({'disabled': disabled});
    await audit(disabled ? 'group_disabled' : 'group_reenabled', group.groupId);
  }

  Future<void> _openReview(BuildContext context, GroupEntity group) async {
    await audit('hidden_review_opened', group.groupId);
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _AdminMessagesPage(group: group),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final adminRef = db.collection('adminUsers').doc(currentUid);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminDashboardTitle)),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: adminRef.snapshots(),
        builder: (context, auth) {
          if (auth.hasError) return Center(child: Text(l10n.adminAccessCheckFailed));
          if (!auth.hasData) return EgymtLoading();
          if (auth.data?.data()?['role'] != 'superadmin') {
            return Center(child: Text(l10n.adminNotAuthorized));
          }
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db.collection('groups').snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) return Center(child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(l10n.adminGroupsLoadFailed(snapshot.error.toString())),
              ));
              if (!snapshot.hasData) return EgymtLoading();
              final groups = snapshot.data!.docs.map((d) => GroupModel.fromSnapshot(d)).toList()
                ..sort((a, b) => a.groupName.toLowerCase().compareTo(b.groupName.toLowerCase()));
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  EgymtCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Icon(Icons.admin_panel_settings_outlined, color: egOrange, size: 40),
                    const SizedBox(height: 8),
                    Text(l10n.adminVerifiedTitle,
                      style: TextStyle(color: egText, fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(l10n.adminVerifiedDescription,
                      style: TextStyle(color: egMuted, height: 1.4)),
                  ])),
                  const SizedBox(height: 16),
                  Text(l10n.adminAllGroupsCount(groups.length),
                    style: TextStyle(color: egText, fontSize: 17, fontWeight: FontWeight.w700)),
                  if (groups.isEmpty) Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(l10n.adminNoGroups, textAlign: TextAlign.center)),
                  ...groups.map((group) => _AdminGroupTile(
                    group: group,
                    uid: currentUid,
                    onReview: () => _openReview(context, group),
                    onJoin: () async {
                      try {
                        await join(group);
                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.adminJoinSuccess)));
                      } catch (e) {
                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.adminJoinFailed(e.toString()))));
                      }
                    },
                    onToggle: () async {
                      try {
                        await setDisabled(group, !group.disabled);
                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(group.disabled
                            ? l10n.adminGroupReenabled
                            : l10n.adminGroupDisabled)));
                      } catch (e) {
                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.adminActionFailed(e.toString()))));
                      }
                    },
                  )),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _AdminGroupTile extends StatelessWidget {
  final GroupEntity group;
  final String uid;
  final VoidCallback onReview;
  final VoidCallback onJoin;
  final VoidCallback onToggle;
  const _AdminGroupTile({required this.group, required this.uid, required this.onReview, required this.onJoin, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final member = FirebaseFirestore.instance.collection('groupChatChannel').doc(group.groupId)
      .collection('members').doc(uid);
    return Card(
      color: egSurface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(group.groupName.isEmpty ? group.groupId : group.groupName,
            style: TextStyle(color: egText, fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          Text(group.disabled ? l10n.adminGroupDisabledStatus : l10n.adminGroupActiveStatus,
            style: TextStyle(color: group.disabled ? egError : egMuted, fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            OutlinedButton.icon(onPressed: onReview, icon: const Icon(Icons.visibility_outlined),
              label: Text(l10n.adminHiddenReviewAction)),
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: member.snapshots(),
              builder: (context, s) {
                final isMember = s.data?.exists == true;
                return OutlinedButton.icon(onPressed: isMember ? null : onJoin,
                  icon: Icon(isMember ? Icons.check : Icons.group_add_outlined),
                  label: Text(isMember ? l10n.adminVisibleMember : l10n.adminJoinAction));
              }),
            OutlinedButton.icon(onPressed: onToggle,
              icon: Icon(group.disabled ? Icons.lock_open : Icons.lock_outline),
              label: Text(group.disabled ? l10n.adminReenableGroup : l10n.adminDisableGroup)),
          ]),
        ]),
      ),
    );
  }
}

class _AdminMessagesPage extends StatelessWidget {
  final GroupEntity group;
  const _AdminMessagesPage({required this.group});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final query = FirebaseFirestore.instance.collection('groupChatChannel').doc(group.groupId)
      .collection('messages').orderBy('time', descending: true);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminHiddenReviewTitle(group.groupName))),
      body: Column(children: [
        Container(width: double.infinity, color: egSurface, padding: const EdgeInsets.all(10),
          child: Text(l10n.adminHiddenReviewNotice,
            textAlign: TextAlign.center, style: TextStyle(color: egMuted, fontSize: 12))),
        Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: query.snapshots(),
          builder: (context, s) {
            if (s.hasError) return Center(child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(l10n.adminMessagesLoadFailed(s.error.toString()))));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            if (s.data!.docs.isEmpty) return Center(child: Text(l10n.adminNoMessages));
            return ListView.builder(
              reverse: true,
              padding: const EdgeInsets.all(12),
              itemCount: s.data!.docs.length,
              itemBuilder: (context, i) {
                final data = s.data!.docs[i].data();
                final sender = data['senderName'] is String ? data['senderName'] as String : l10n.adminUserFallback;
                final type = data['type'] is String ? data['type'] as String : 'TEXT';
                final content = data['content'] is String ? data['content'] as String : '';
                final shown = type == 'TEXT' ? content : (type == 'IMAGE'
                  ? l10n.adminImageMessage + content
                  : type == 'AUDIO' ? l10n.adminAudioMessage + content : type);
                final timestamp = data['time'];
                final date = timestamp is Timestamp ? timestamp.toDate().toLocal().toString() : '';
                return Card(color: egSurface, child: ListTile(
                  title: Text(sender, style: TextStyle(color: egOrange, fontWeight: FontWeight.w600)),
                  subtitle: SelectableText(shown, style: TextStyle(color: egText)),
                  trailing: date.isEmpty ? null : Text(date, style: TextStyle(color: egMuted, fontSize: 10)),
                ));
              },
            );
          },
        )),
      ]),
    );
  }
}
