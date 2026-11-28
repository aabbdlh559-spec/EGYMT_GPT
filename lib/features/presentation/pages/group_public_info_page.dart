import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:self_host_group_chat_app/features/data/groups/firestore_groups_backend.dart';
import 'package:self_host_group_chat_app/features/data/groups/groups_backend.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/single_chat_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';
import 'package:self_host_group_chat_app/page_const.dart';

/// Public information about a group found in discovery, and the way in: a join
/// request for public groups. Private groups are not offered here; they need an
/// invite. Nothing on this page reveals messages.
class GroupPublicInfoPage extends StatefulWidget {
  final GroupEntity group;
  final String uid;

  /// Injected by tests; built from Firestore in the app.
  final GroupsBackend? backend;

  const GroupPublicInfoPage({Key? key, required this.group, required this.uid, this.backend})
      : super(key: key);

  @override
  _GroupPublicInfoPageState createState() => _GroupPublicInfoPageState();
}

class _GroupPublicInfoPageState extends State<GroupPublicInfoPage> {
  late final GroupsBackend _backend;
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;
  bool _isMember = false;
  JoinRequestState _request = JoinRequestState.none;

  @override
  void initState() {
    super.initState();
    _backend = widget.backend ?? FirestoreGroupsBackend(FirebaseFirestore.instance);
    _load();
  }

  Future<void> _load() async {
    try {
      final member = await _backend.isMember(widget.group.groupId, widget.uid);
      final request = member
          ? JoinRequestState.none
          : await _backend.joinRequestState(widget.group.groupId, widget.uid);
      if (!mounted) return;
      setState(() {
        _isMember = member;
        _request = request;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _sendRequest() async {
    if (_busy) return;
    final l10n = context.l10n;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.groupJoinRequestTitle),
        content: Text(l10n.groupJoinRequestBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false), child: Text(l10n.cancel)),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(l10n.groupJoinRequestSend)),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _backend.sendJoinRequest(widget.group.groupId, widget.uid);
      if (!mounted) return;
      setState(() => _request = JoinRequestState.pending);
      _message(l10n.groupJoinRequestSent);
    } catch (_) {
      _message(l10n.groupJoinRequestFailedRules);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelRequest() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      await _backend.cancelJoinRequest(widget.group.groupId, widget.uid);
      if (!mounted) return;
      setState(() => _request = JoinRequestState.none);
      _message(l10n.groupInfoRequestCancelled);
    } catch (_) {
      _message(l10n.errUnknown);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open() {
    Navigator.of(context).pushReplacementNamed(
      PageConst.singleChatPage,
      arguments: SingleChatEntity(
        username: currentUserName(context, widget.uid),
        groupId: widget.group.groupId,
        groupName: widget.group.groupName,
        uid: widget.uid,
      ),
    );
  }

  Widget _actions() {
    final l10n = context.l10n;
    if (_loading) return EgymtLoading();
    if (_failed) return loadErrorView(l10n.groupInfoLoadFailed);
    if (_isMember) {
      return EgymtButton(label: l10n.groupInfoOpen, icon: Icons.chat_bubble_outline, onTap: _open);
    }
    if (widget.group.joinMode == 'inviteOnly') {
      return Text(l10n.groupInviteRequired, textAlign: TextAlign.center, style: TextStyle(color: egMuted));
    }
    if (_request == JoinRequestState.pending || _request == JoinRequestState.approved) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.groupJoinPending,
              textAlign: TextAlign.center, style: TextStyle(color: egOrange)),
          SizedBox(height: 12),
          EgymtButton(
            label: l10n.groupInfoCancelRequest,
            outlined: true,
            busy: _busy,
            onTap: _request == JoinRequestState.pending ? _cancelRequest : null,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_request == JoinRequestState.rejected) ...[
          Text(l10n.groupInfoRejected, textAlign: TextAlign.center, style: TextStyle(color: egMuted)),
          SizedBox(height: 12),
        ],
        EgymtButton(
          label: l10n.groupJoinRequestSend,
          icon: Icons.person_add_alt_1,
          busy: _busy,
          onTap: _sendRequest,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final group = widget.group;
    final limit = int.tryParse(group.limitUsers);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.groupInfoTitle)),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.all(20),
          children: [
            Center(child: EgymtAvatar(imageUrl: group.groupProfileImage, size: 96)),
            SizedBox(height: 16),
            Text(
              group.groupName,
              textAlign: TextAlign.center,
              style: TextStyle(color: egText, fontSize: 22, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 6),
            Text(
              groupCategoryLabel(l10n, group.category),
              textAlign: TextAlign.center,
              style: TextStyle(color: egMuted),
            ),
            SizedBox(height: 20),
            EgymtCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.groupInfoId, style: TextStyle(color: egMuted, fontSize: 12)),
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(group.groupId,
                            style: TextStyle(color: egText, fontSize: 14)),
                      ),
                      IconButton(
                        tooltip: l10n.groupInfoCopyId,
                        icon: Icon(Icons.copy, color: egOrange, size: 20),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: group.groupId));
                          _message(l10n.groupInfoIdCopied);
                        },
                      ),
                    ],
                  ),
                  if (limit != null) ...[
                    SizedBox(height: 8),
                    Text(l10n.groupInfoLimit(limit), style: TextStyle(color: egMuted)),
                  ],
                  SizedBox(height: 8),
                  Text(l10n.groupInfoPublicNote, style: TextStyle(color: egMuted, height: 1.5)),
                ],
              ),
            ),
            SizedBox(height: 24),
            _actions(),
          ],
        ),
      ),
    );
  }
}
