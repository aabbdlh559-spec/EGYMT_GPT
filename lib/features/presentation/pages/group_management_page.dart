import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/groups/firestore_groups_backend.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_capabilities.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_service.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/group_model.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/group_owner_actions.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Group information and, where the published Firestore rules allow it, management.
///
/// With the rules published today only these work:
///  - reading the group document (name, image, owner);
///  - reading the current user's own membership document (their role).
/// Everything else is controlled by [GroupCapabilities] and stays hidden until the
/// matching rule is approved and published (see PROPOSED_FIRESTORE_RULES.md).
class GroupManagementPage extends StatefulWidget {
  final String groupId;
  final String currentUid;

  const GroupManagementPage({Key? key, required this.groupId, required this.currentUid})
      : super(key: key);

  @override
  _GroupManagementPageState createState() => _GroupManagementPageState();
}

class _GroupManagementPageState extends State<GroupManagementPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const GroupActionPolicy _policy = GroupActionPolicy();
  late final GroupService _groupService = GroupService(FirestoreGroupsBackend(_db));
  bool _creatingInvite = false;
  String? _latestInviteCode;
  bool _latestInviteRevoked = false;

  Future<void> _recordActivity(String action, {String? targetUid}) async {
    try {
      await _db.collection('groupChatChannel').doc(widget.groupId)
          .collection('activity').add({
        'actorUid': widget.currentUid,
        'action': action,
        if (targetUid != null) 'targetUid': targetUid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      // Activity history is an optional feature until its proposed rules are approved.
      debugPrint('Group activity log unavailable: $error');
    }
  }

  late final DocumentReference<Map<String, dynamic>> _groupRef =
      _db.collection('groups').doc(widget.groupId);
  late final CollectionReference<Map<String, dynamic>> _membersRef =
      _db.collection('groupChatChannel').doc(widget.groupId).collection('members');

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.gmTitle)),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _groupRef.snapshots(),
        builder: (context, groupSnap) {
          if (groupSnap.hasError) return loadErrorView(l10n.gmGroupLoadFailed);
          if (!groupSnap.hasData) return EgymtLoading();
          final group = groupSnap.data!.data();
          if (group == null) {
            return EgymtEmptyState(icon: Icons.search_off, message: l10n.gmGroupMissing);
          }
          final ownerUid = group['uid'] as String? ?? '';
          final isOwner = widget.currentUid == ownerUid;

          // The user's own membership document is readable under the published rules.
          return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _membersRef.doc(widget.currentUid).snapshots(),
            builder: (context, mineSnap) {
              final myRole = isOwner
                  ? 'owner'
                  : (mineSnap.data?.data()?['role'] as String? ?? 'member');
              return ListView(
                padding: EdgeInsets.all(16),
                children: [
                  _GroupDetails(
                    groupId: widget.groupId,
                    groupName: group['groupName'] as String? ?? '',
                    imageUrl: group['groupProfileImage'] as String? ?? '',
                    backgroundImageUrl: group['groupBackgroundImage'] as String? ?? '',
                    ownerUid: ownerUid,
                    myRole: myRole,
                    canEdit: _policy.canEditDetails(isOwner: isOwner, role: myRole),
                    canManageSettings: isOwner || myRole == 'moderator',
                    readOnly: group['readOnly'] == true,
                    onMessage: _message,
                  ),
                  SizedBox(height: 24),
                  if (_policy.listsMembers)
                    _membersSection(isOwner: isOwner, myRole: myRole)
                  else
                    _membersUnavailable(),
                  if (isOwner || myRole == 'moderator') ...[
                    SizedBox(height: 24),
                    _joinRequestsSection(),
                    SizedBox(height: 16),
                    _invitesSection(),
                    if (GroupCapabilities.activityLog) ...[
                      SizedBox(height: 16),
                      _activitySection(),
                    ],
                  ],
                  // Leaving and deleting sit at the bottom, away from everyday
                  // settings, and are two separate choices.
                  SizedBox(height: 24),
                  _leaveOrDeleteSection(
                    group: GroupModel.fromSnapshot(groupSnap.data!),
                    isOwner: isOwner,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// Leaving and deleting are separate choices.
  /// - Owner: "transfer ownership and leave" (the group continues under a new
  ///   owner) and "delete group" (everything is removed, after a confirmation).
  /// - Any other member: "leave group". Members can never delete a group.
  Widget _leaveOrDeleteSection({required GroupEntity group, required bool isOwner}) {
    final l10n = context.l10n;
    final canLeave = GroupCapabilities.leaveGroup;
    final canDelete = GroupCapabilities.deleteGroup;
    if (isOwner && !canLeave && !canDelete) return SizedBox.shrink();
    if (!isOwner && !canLeave) return SizedBox.shrink();
    return EgymtCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EgymtSectionTitle(l10n.gmDangerZoneTitle),
          SizedBox(height: 12),
          if (isOwner) ...[
            if (canLeave)
              OutlinedButton.icon(
                onPressed: () => _finish(transferAndLeaveFlow(context, _groupService, group, widget.currentUid)),
                icon: Icon(Icons.swap_horiz),
                label: Text(l10n.gmTransferLeaveButton),
              ),
            if (canLeave && canDelete) SizedBox(height: 10),
            if (canDelete)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: egError),
                onPressed: () => _finish(deleteGroupFlow(context, _groupService, group.groupId)),
                icon: Icon(Icons.delete_outline),
                label: Text(l10n.gmDeleteGroup),
              ),
          ] else
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: egError),
              onPressed: () => _finish(leaveGroupFlow(context, _groupService, group, widget.currentUid)),
              icon: Icon(Icons.logout),
              label: Text(l10n.groupLeaveAction),
            ),
        ],
      ),
    );
  }

  /// After the owner left or deleted the group (or a member left), this page has
  /// nothing left to show, so go back to the home screen.
  Future<void> _finish(Future<bool> action) async {
    final done = await action;
    if (done && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Widget _activitySection() {
    final l10n = context.l10n;
    final ref = _db.collection('groupChatChannel').doc(widget.groupId).collection('activity');
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: ref.orderBy('createdAt', descending: true).limit(25).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return loadErrorView(l10n.gmActivityLoadFailed);
        if (!snapshot.hasData) return EgymtLoading();
        final entries = snapshot.data!.docs;
        return EgymtCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EgymtSectionTitle(l10n.gmActivityTitle),
              if (entries.isEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(l10n.gmActivityEmpty, style: TextStyle(color: egMuted)),
                ),
              ...entries.map((entry) {
                final data = entry.data();
                final action = data['action'] as String? ?? '';
                final target = data['targetUid'] as String?;
                final label = action == 'join_approved' ? l10n.gmActivityApproved
                    : action == 'join_rejected' ? l10n.gmActivityRejected
                    : action == 'member_promoted' ? l10n.gmActivityPromoted
                    : action == 'member_demoted' ? l10n.gmActivityDemoted
                    : action == 'member_removed' ? l10n.gmActivityRemoved
                    : action == 'invite_created' ? l10n.gmActivityInviteCreated
                    : action == 'invite_revoked' ? l10n.gmActivityInviteRevoked
                    : l10n.gmActivityOther;
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(label, style: TextStyle(color: egText, fontSize: 13)),
                  subtitle: target == null ? null : Text(target, style: TextStyle(color: egMuted, fontSize: 11)),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Widget _invitesSection() {
    final l10n = context.l10n;
    return EgymtCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EgymtSectionTitle(l10n.gmInvitesTitle),
          SizedBox(height: 8),
          Text(l10n.gmInvitesDescription, style: TextStyle(color: egMuted, height: 1.4)),
          SizedBox(height: 12),
          EgymtButton(
            label: l10n.gmCreateInvite,
            busy: _creatingInvite,
            onTap: _createInvite,
          ),
          if (_latestInviteCode != null) ...[
            SizedBox(height: 12),
            SelectableText(
              _latestInviteCode!,
              textAlign: TextAlign.center,
              style: TextStyle(color: egOrange, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 2),
            ),
            SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _latestInviteRevoked ? null : () async {
                await Clipboard.setData(ClipboardData(text: _latestInviteCode!));
                _message(l10n.gmInviteCopied);
              },
              icon: Icon(Icons.copy),
              label: Text(l10n.gmCopyInvite),
            ),
            if (!_latestInviteRevoked)
              TextButton(
                onPressed: _revokeLatestInvite,
                child: Text(l10n.gmRevokeInvite, style: TextStyle(color: egError)),
              )
            else
              Text(l10n.gmInviteRevoked, textAlign: TextAlign.center, style: TextStyle(color: egMuted)),
          ],
        ],
      ),
    );
  }

  Future<void> _revokeLatestInvite() async {
    final code = _latestInviteCode;
    if (code == null || _latestInviteRevoked) return;
    final l10n = context.l10n;
    try {
      await _db.collection('groupInvites').doc(code).update({'revoked': true});
      if (mounted) setState(() => _latestInviteRevoked = true);
      await _recordActivity('invite_revoked');
      _message(l10n.gmInviteRevoked);
    } catch (_) {
      _message(l10n.gmInviteRevokeFailed);
    }
  }

  Future<void> _createInvite() async {
    if (_creatingInvite) return;
    final l10n = context.l10n;
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final code = List.generate(10, (_) => alphabet[random.nextInt(alphabet.length)]).join();
    final inviteRef = _db.collection('groupInvites').doc(code);
    setState(() => _creatingInvite = true);
    try {
      await _db.runTransaction((transaction) async {
        final existing = await transaction.get(inviteRef);
        if (existing.exists) throw StateError('Invite code collision');
        transaction.set(inviteRef, {
          'groupId': widget.groupId,
          'createdBy': widget.currentUid,
          'createdAt': FieldValue.serverTimestamp(),
          'expiresAt': Timestamp.fromDate(DateTime.now().add(Duration(days: 7))),
          'revoked': false,
          'maxUses': 1,
          'uses': 0,
        });
      });
      await _recordActivity('invite_created');
      if (mounted) setState(() { _latestInviteCode = code; _latestInviteRevoked = false; });
      _message(l10n.gmInviteCreated);
    } catch (_) {
      _message(l10n.gmInviteCreateFailed);
    } finally {
      if (mounted) setState(() => _creatingInvite = false);
    }
  }

  Widget _joinRequestsSection() {
    final l10n = context.l10n;
    final requestsRef = _db.collection('groupChatChannel')
        .doc(widget.groupId).collection('joinRequests');
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: requestsRef.where('status', isEqualTo: 'pending').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return loadErrorView(l10n.gmMembersLoadFailed);
        if (!snapshot.hasData) return EgymtLoading();
        final requests = snapshot.data!.docs;
        return EgymtCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EgymtSectionTitle(l10n.gmJoinRequestsTitle + ' (' + requests.length.toString() + ')'),
              if (requests.isEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(l10n.gmNoPendingJoinRequests, style: TextStyle(color: egMuted)),
                ),
              ...requests.map((request) {
                final uid = request.id;
                return Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      Expanded(child: Text(uid, style: TextStyle(color: egText), overflow: TextOverflow.ellipsis)),
                      TextButton(
                        onPressed: () => _reviewJoinRequest(uid, approve: false),
                        child: Text(l10n.gmJoinRequestReject, style: TextStyle(color: egError)),
                      ),
                      TextButton(
                        onPressed: () => _reviewJoinRequest(uid, approve: true),
                        child: Text(l10n.gmJoinRequestApprove, style: TextStyle(color: egOrange)),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Future<void> _reviewJoinRequest(String requesterUid, {required bool approve}) async {
    final l10n = context.l10n;
    final requestRef = _db.collection('groupChatChannel')
        .doc(widget.groupId).collection('joinRequests').doc(requesterUid);
    final memberRef = _membersRef.doc(requesterUid);
    try {
      final approved = await _db.runTransaction<bool>((transaction) async {
        final requestSnapshot = await transaction.get(requestRef);
        final memberSnapshot = await transaction.get(memberRef);
        if (!requestSnapshot.exists ||
            requestSnapshot.data()?['status'] != 'pending') {
          throw StateError('This request has already been reviewed');
        }
        if (memberSnapshot.exists) {
          transaction.update(requestRef, {
            'status': 'rejected',
            'reviewedBy': widget.currentUid,
            'reviewedAt': FieldValue.serverTimestamp(),
          });
          return false;
        }
        transaction.update(requestRef, {
          'status': approve ? 'approved' : 'rejected',
          'reviewedBy': widget.currentUid,
          'reviewedAt': FieldValue.serverTimestamp(),
        });
        if (approve) {
          transaction.set(memberRef, {
            'uid': requesterUid,
            'role': 'member',
            'joinedAt': FieldValue.serverTimestamp(),
          });
        }
        return approve;
      });
      await _recordActivity(approved ? 'join_approved' : 'join_rejected', targetUid: requesterUid);
      _message(approved ? l10n.gmJoinRequestApproved : l10n.gmJoinRequestRejected);
    } catch (_) {
      _message(l10n.gmJoinRequestReviewFailed);
    }
  }

  /// Shown while the rules do not allow listing members. It says so plainly instead of
  /// showing an empty or failing list.
  Widget _membersUnavailable() {
    final l10n = context.l10n;
    return EgymtCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, color: egMuted, size: 20),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              l10n.gmMembersUnavailable,
              style: TextStyle(color: egMuted, height: 1.5, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _membersSection({required bool isOwner, required String myRole}) {
    final l10n = context.l10n;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _membersRef.snapshots(),
      builder: (context, memberSnap) {
        if (memberSnap.hasError) return loadErrorView(l10n.gmMembersLoadFailed);
        if (!memberSnap.hasData) return EgymtLoading();
        final members = memberSnap.data!.docs;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EgymtSectionTitle(l10n.gmMembersTitle(members.length)),
            SizedBox(height: 10),
            ...members.map((member) {
              final role = member.data()['role'] as String? ?? 'member';
              final isSelf = member.id == widget.currentUid;
              final canRemove = _policy.canRemoveMember(
                actorRole: myRole,
                targetRole: role,
                isSelf: isSelf,
              );
              final canChangeRole = _policy.canChangeRole(
                actorRole: myRole,
                targetRole: role,
                isSelf: isSelf,
              );
              return _MemberTile(
                uid: member.id,
                role: role,
                canRemove: canRemove,
                canPromote: canChangeRole && role == 'member',
                canDemote: canChangeRole && role == 'moderator',
                onPromote: () => _changeRole(member.id, 'moderator'),
                onDemote: () => _changeRole(member.id, 'member'),
                onRemove: () => _removeMember(member.id),
              );
            }),
          ],
        );
      },
    );
  }

  Future<void> _changeRole(String uid, String role) async {
    final l10n = context.l10n;
    try {
      await _membersRef.doc(uid).update({'role': role});
      await _recordActivity(role == 'moderator' ? 'member_promoted' : 'member_demoted', targetUid: uid);
      _message(role == 'moderator' ? l10n.gmPromoted : l10n.gmDemoted);
    } catch (_) {
      _message(l10n.gmRoleChangeFailed);
    }
  }

  Future<void> _removeMember(String uid) async {
    final l10n = context.l10n;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: egCharcoal,
        title: Text(l10n.gmRemoveTitle, style: TextStyle(color: egText)),
        content: Text(l10n.gmRemoveBody, style: TextStyle(color: egMuted)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel, style: TextStyle(color: egMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.gmRemove, style: TextStyle(color: egError)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _membersRef.doc(uid).delete();
      await _recordActivity('member_removed', targetUid: uid);
      _message(l10n.gmRemoved);
    } catch (_) {
      _message(l10n.gmRemoveFailed);
    }
  }
}

String roleLabel(AppLocalizations l10n, String role) {
  if (role == 'owner') return l10n.gmRoleOwner;
  if (role == 'moderator') return l10n.gmRoleModerator;
  return l10n.gmRoleMember;
}

class _GroupDetails extends StatefulWidget {
  final String groupId;
  final String groupName;
  final String imageUrl;
  final String backgroundImageUrl;
  final String ownerUid;
  final String myRole;
  final bool canEdit;
  final bool canManageSettings;
  final bool readOnly;
  final ValueChanged<String> onMessage;

  const _GroupDetails({
    required this.groupId,
    required this.groupName,
    required this.imageUrl,
    required this.backgroundImageUrl,
    required this.ownerUid,
    required this.myRole,
    required this.canEdit,
    required this.canManageSettings,
    required this.readOnly,
    required this.onMessage,
  });

  @override
  _GroupDetailsState createState() => _GroupDetailsState();
}

class _GroupDetailsState extends State<_GroupDetails> {
  late final TextEditingController _name = TextEditingController(text: widget.groupName);
  late final TextEditingController _image = TextEditingController(text: widget.imageUrl);
  bool _saving = false;
  bool _savingBackground = false;
  bool _savingReadOnly = false;

  @override
  void didUpdateWidget(covariant _GroupDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Refresh the fields when someone else changes the group, without resetting text
    // that the current editor is typing.
    if (oldWidget.groupName != widget.groupName) _name.text = widget.groupName;
    if (oldWidget.imageUrl != widget.imageUrl) _image.text = widget.imageUrl;
  }

  @override
  void dispose() {
    _name.dispose();
    _image.dispose();
    super.dispose();
  }

  Future<void> _setReadOnly(bool value) async {
    if (_savingReadOnly) return;
    final l10n = context.l10n;
    setState(() => _savingReadOnly = true);
    try {
      await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).update({'readOnly': value});
      widget.onMessage(value ? l10n.gmReadOnlyEnabled : l10n.gmReadOnlyDisabled);
    } catch (_) {
      widget.onMessage(l10n.gmReadOnlySaveFailed);
    } finally {
      if (mounted) setState(() => _savingReadOnly = false);
    }
  }

  Future<void> _chooseGroupBackground() async {
    if (!widget.canManageSettings || _savingBackground) return;
    final l10n = context.l10n;
    final imagesQuery = FirebaseFirestore.instance
        .collection('groupChatChannel')
        .doc(widget.groupId)
        .collection('messages')
        .where('type', isEqualTo: 'IMAGE')
        .limit(80);

    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: egSurface,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: 440,
          child: Column(
            children: [
              ListTile(
                title: Text(l10n.gmBackgroundChoose, style: TextStyle(color: egText, fontWeight: FontWeight.w700)),
                trailing: IconButton(
                  icon: Icon(Icons.close, color: egMuted),
                  onPressed: () => Navigator.pop(sheetContext),
                ),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: imagesQuery.snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(child: Text(l10n.gmBackgroundLoadFailed, style: TextStyle(color: egMuted)));
                    }
                    if (!snapshot.hasData) return Center(child: CircularProgressIndicator());
                    final urls = snapshot.data!.docs
                        .map((doc) => doc.data()['content'])
                        .whereType<String>()
                        .where((url) => url.startsWith('https://') || url.startsWith('http://'))
                        .toSet()
                        .toList();
                    if (urls.isEmpty) {
                      return Center(child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(l10n.gmBackgroundEmpty, textAlign: TextAlign.center,
                            style: TextStyle(color: egMuted)),
                      ));
                    }
                    return GridView.builder(
                      padding: EdgeInsets.all(12),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemCount: urls.length,
                      itemBuilder: (context, index) => InkWell(
                        onTap: () => Navigator.pop(sheetContext, urls[index]),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(urls[index], fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              color: egCharcoal,
                              child: Icon(Icons.broken_image_outlined, color: egMuted),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    await _saveGroupBackground(selected);
  }

  Future<void> _saveGroupBackground(String imageUrl) async {
    if (_savingBackground) return;
    final l10n = context.l10n;
    setState(() => _savingBackground = true);
    try {
      await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).update({
        'groupBackgroundImage': imageUrl,
      });
      widget.onMessage(imageUrl.isEmpty ? l10n.gmBackgroundCleared : l10n.gmBackgroundSaved);
    } catch (_) {
      widget.onMessage(l10n.gmBackgroundSaveFailed);
    } finally {
      if (mounted) setState(() => _savingBackground = false);
    }
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final name = _name.text.trim();
    final imageUrl = _image.text.trim();
    if (name.isEmpty || name.length > 80) {
      widget.onMessage(l10n.gmNameInvalid);
      return;
    }
    if (imageUrl.isNotEmpty && !(imageUrl.startsWith('https://') || imageUrl.startsWith('http://'))) {
      widget.onMessage(l10n.gmImageInvalid);
      return;
    }
    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).update({
        'groupName': name,
        'groupProfileImage': imageUrl,
      });
      widget.onMessage(l10n.gmSaved);
    } catch (_) {
      widget.onMessage(l10n.gmSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return EgymtCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              EgymtAvatar(imageUrl: widget.imageUrl, size: 64),
              SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.groupName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: egText, fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '${l10n.gmYourRole}: ${roleLabel(l10n, widget.myRole)}',
                      style: TextStyle(color: egOrange, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 14),
          Divider(color: egBorder, height: 1),
          SizedBox(height: 12),
          _OwnerRow(ownerUid: widget.ownerUid),
          if (widget.canManageSettings) ...[
            SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _savingBackground ? null : _chooseGroupBackground,
              icon: _savingBackground
                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(Icons.wallpaper_outlined),
              label: Text(l10n.gmBackgroundChoose),
            ),
            if (widget.backgroundImageUrl.isNotEmpty) ...[
              SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(widget.backgroundImageUrl, height: 110, width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => SizedBox.shrink()),
              ),
              TextButton.icon(
                onPressed: _savingBackground ? null : () => _saveGroupBackground(''),
                icon: Icon(Icons.hide_image_outlined),
                label: Text(l10n.gmBackgroundClear),
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: widget.readOnly,
              onChanged: _savingReadOnly ? null : _setReadOnly,
              title: Text(l10n.gmReadOnlyTitle, style: TextStyle(color: egText)),
              subtitle: Text(l10n.gmReadOnlyDescription, style: TextStyle(color: egMuted, fontSize: 12)),
              secondary: _savingReadOnly
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(Icons.campaign_outlined, color: egOrange),
            ),
          ],
          if (widget.canEdit) ...[
            SizedBox(height: 16),
            EgymtField(controller: _name, hint: l10n.gmGroupName, icon: Icons.groups_outlined),
            SizedBox(height: 10),
            EgymtField(
              controller: _image,
              hint: l10n.gmImageLink,
              icon: Icons.image_outlined,
              keyboardType: TextInputType.url,
            ),
            SizedBox(height: 14),
            EgymtButton(label: l10n.save, busy: _saving, onTap: _save),
          ],
        ],
      ),
    );
  }
}

/// Shows the group owner's name. `users/{uid}` is readable by signed-in users.
class _OwnerRow extends StatelessWidget {
  final String ownerUid;

  const _OwnerRow({required this.ownerUid});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (ownerUid.isEmpty) return SizedBox.shrink();
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(ownerUid).get(),
      builder: (context, snapshot) {
        final name = (snapshot.data?.data()?['name'] as String? ?? '').trim();
        return Row(
          children: [
            Icon(Icons.shield_outlined, size: 18, color: egMuted),
            SizedBox(width: 10),
            Text('${l10n.gmOwner}: ', style: TextStyle(color: egMuted, fontSize: 13)),
            Expanded(
              child: Text(
                name.isEmpty ? l10n.unnamedUser : name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: egText, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MemberTile extends StatelessWidget {
  final String uid;
  final String role;
  final bool canRemove;
  final bool canPromote;
  final bool canDemote;
  final VoidCallback onPromote;
  final VoidCallback onDemote;
  final VoidCallback onRemove;

  const _MemberTile({
    required this.uid,
    required this.role,
    required this.canRemove,
    required this.canPromote,
    required this.canDemote,
    required this.onPromote,
    required this.onDemote,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        final name = (data?['name'] as String? ?? '').trim();
        final privileged = role == 'moderator' || role == 'owner';
        return Container(
          margin: EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: egCharcoal,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: egBorder),
          ),
          child: ListTile(
            leading: EgymtAvatar(imageUrl: data?['profileUrl'] as String?, size: 40),
            title: Text(name.isEmpty ? l10n.unnamedUser : name, style: TextStyle(color: egText)),
            subtitle: Text(
              roleLabel(l10n, role),
              style: TextStyle(color: privileged ? egOrange : egMuted),
            ),
            trailing: (canRemove || canPromote || canDemote)
                ? PopupMenuButton<String>(
                    color: egSurface,
                    onSelected: (value) {
                      if (value == 'promote') onPromote();
                      if (value == 'demote') onDemote();
                      if (value == 'remove') onRemove();
                    },
                    itemBuilder: (_) => [
                      if (canPromote) PopupMenuItem(value: 'promote', child: Text(l10n.gmPromote)),
                      if (canDemote) PopupMenuItem(value: 'demote', child: Text(l10n.gmDemote)),
                      if (canRemove) PopupMenuItem(value: 'remove', child: Text(l10n.gmRemove)),
                    ],
                  )
                : null,
          ),
        );
      },
    );
  }
}
