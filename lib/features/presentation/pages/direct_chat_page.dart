import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:self_host_group_chat_app/features/data/remote/data_sources/storage_provider.dart';
import 'package:self_host_group_chat_app/features/data/direct_chat/direct_chat_errors.dart';
import 'package:self_host_group_chat_app/features/data/direct_chat/direct_chat_service.dart';
import 'package:self_host_group_chat_app/features/data/direct_chat/message_rules.dart';
import 'package:self_host_group_chat_app/features/data/friends/firestore_friends_backend.dart';
import 'package:self_host_group_chat_app/features/data/friends/friend_service.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_logic.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_service.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/direct_chat/direct_chat_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/media_message_content.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/user_profile_navigation.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Private chat between the current user and one other user.
class DirectChatPage extends StatelessWidget {
  final String myUid;
  final String myName;
  final String otherUid;
  final String otherName;

  const DirectChatPage({
    Key? key,
    required this.myUid,
    required this.myName,
    required this.otherUid,
    required this.otherName,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return BlocProvider<DirectChatCubit>(
      create: (_) => DirectChatCubit(
        service: DirectChatService(),
        myUid: myUid,
        myName: myName,
        otherUid: otherUid,
      )..open(),
      child: _DirectChatView(myUid: myUid, otherUid: otherUid, otherName: otherName),
    );
  }
}

class _DirectChatView extends StatefulWidget {
  final String myUid;
  final String otherUid;
  final String otherName;

  const _DirectChatView({required this.myUid, required this.otherUid, required this.otherName});

  @override
  _DirectChatViewState createState() => _DirectChatViewState();
}

class _DirectChatViewState extends State<_DirectChatView> {
  static const List<String> _directReactionChoices = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
  late final Stream<PresenceData?> _presenceStream = PresenceRepository().watch(widget.otherUid);
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _otherProfileStream = FirebaseFirestore.instance.collection('users').doc(widget.otherUid).snapshots();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _myBlockStream = FirebaseFirestore.instance.collection('users').doc(widget.myUid).collection('blocked').doc(widget.otherUid).snapshots();
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _sending = false;
  bool _recordingVoice = false;
  File? _voicePreviewFile;
  bool _voicePreviewPlaying = false;
  final AudioPlayer _voicePreviewPlayer = AudioPlayer();
  StreamSubscription<PlayerState>? _voicePreviewStateSubscription;
  final ImagePicker _mediaPicker = ImagePicker();
  final AudioRecorder _voiceRecorder = AudioRecorder();
  bool _searchMode = false;
  ReplyPreview? _replyTo;
  TextMessageEntity? _editing;
  int _lastCount = 0;
  bool _typingOn = false;
  Timer? _typingTimer;

  @override
  void initState() {
    super.initState();
    _voicePreviewStateSubscription = _voicePreviewPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() => _voicePreviewPlaying = state == PlayerState.playing);
    });
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _controller.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    _voicePreviewStateSubscription?.cancel();
    unawaited(_voicePreviewPlayer.dispose());
    unawaited(_voiceRecorder.dispose());
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _showError(DirectChatError error) {
    if (!mounted) return;
    _showMessage(directChatErrorText(context.l10n, error));
  }

  /// Sends a typing flag once, then clears it after 4 seconds without typing.
  void _onTextChanged(String value) {
    final cubit = context.read<DirectChatCubit>();
    if (value.trim().isEmpty) {
      _typingTimer?.cancel();
      if (_typingOn) {
        _typingOn = false;
        cubit.setTyping(false);
      }
      return;
    }
    if (!_typingOn) {
      _typingOn = true;
      cubit.setTyping(true);
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(Duration(seconds: 4), () {
      _typingOn = false;
      if (mounted) context.read<DirectChatCubit>().setTyping(false);
    });
  }

  Future<bool> _isBlockedEitherWay() async {
    final db = FirebaseFirestore.instance;
    final myBlock = await db.collection('users').doc(widget.myUid).collection('blocked').doc(widget.otherUid).get();
    final theirBlock = await db.collection('users').doc(widget.otherUid).collection('blocked').doc(widget.myUid).get();
    return MessageRules.blockedEitherWay(blockedByMe: myBlock.exists, blockedByOther: theirBlock.exists);
  }

  Future<void> _submit() async {
    if (_sending) return;
    final text = _controller.text;
    if (text.trim().isEmpty) return;

    try {
      if (await _isBlockedEitherWay()) {
        _showMessage(context.l10n.mediaBlocked);
        return;
      }
    } catch (_) {
      _showMessage(context.l10n.chatActionFailed);
      return;
    }

    final cubit = context.read<DirectChatCubit>();
    _typingTimer?.cancel();
    if (_typingOn) {
      _typingOn = false;
      cubit.setTyping(false);
    }
    setState(() => _sending = true);

    DirectChatError? error;
    final editing = _editing;
    if (editing != null) {
      error = await cubit.edit(editing, text);
    } else {
      error = await cubit.send(text, replyTo: _replyTo);
    }

    if (!mounted) return;
    setState(() {
      _sending = false;
      if (error == null) {
        _controller.clear();
        _replyTo = null;
        _editing = null;
      }
    });
    if (error != null) _showError(error);
  }

  void _scrollToEndIfNeeded(int count) {
    if (count == _lastCount) return;
    _lastCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _searchMode ? _searchAppBar() : _normalAppBar(),
      body: BlocBuilder<DirectChatCubit, DirectChatState>(
        builder: (context, state) {
          if (state is DirectChatLoaded) {
            if (_searchMode) {
              return _searchResults(state.messages);
            }
            _scrollToEndIfNeeded(state.messages.length);
            return Column(
              children: [
                _blockNotice(),
                _pinnedBanner(state.messages),
                Expanded(child: _messageList(state)),
                if (_replyTo != null || _editing != null) _composerContextBar(),
                _composer(),
              ],
            );
          }
          if (state is DirectChatFailure) {
            return loadErrorView(directChatErrorText(context.l10n, state.reason));
          }
          return Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(egOrange)),
          );
        },
      ),
    );
  }

  PreferredSizeWidget _normalAppBar() {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return AppBar(
      title: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _otherProfileStream,
        builder: (context, profileSnap) {
          final profile = profileSnap.data?.data();
          final avatarUrl = profile?['profileUrl'] as String?;
          final avatarIndex = profile?['avatarIndex'] is int ? profile!['avatarIndex'] as int : null;
          return InkWell(
            onTap: () => openUserProfile(context: context, profileUid: widget.otherUid, currentUid: widget.myUid),
            borderRadius: BorderRadius.circular(24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                EgymtAvatar(imageUrl: avatarUrl, avatarIndex: avatarIndex, size: 38),
                SizedBox(width: 8),
                Flexible(
                  child: BlocBuilder<DirectChatCubit, DirectChatState>(
                    builder: (context, state) {
                      final typing = state is DirectChatLoaded && state.otherTyping;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(widget.otherName, style: TextStyle(fontSize: 17)),
                          if (typing)
                            Text(context.l10n.dcTyping, style: TextStyle(fontSize: 12, color: egOrange))
                          else
                            StreamBuilder<PresenceData?>(
                              stream: _presenceStream,
                              builder: (context, snap) {
                                if (snap.connectionState == ConnectionState.waiting) return SizedBox.shrink();
                                final data = snap.data;
                                final status = data == null
                                    ? const PresenceStatus(PresenceKind.offline)
                                    : data.statusAt(DateTime.now());
                                return Text(
                                  presenceText(context, status),
                                  style: TextStyle(fontSize: 12, color: status.isOnline ? egOnline : egMuted),
                                );
                              },
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
      actions: [
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _myBlockStream,
          builder: (context, blockSnap) {
            final blocked = blockSnap.data?.exists == true;
            return PopupMenuButton<String>(
              icon: Icon(Icons.more_vert),
              onSelected: (choice) async {
                if (choice == 'profile') {
                  openUserProfile(context: context, profileUid: widget.otherUid, currentUid: widget.myUid);
                } else if (choice == 'block' || choice == 'unblock') {
                  final ref = FirebaseFirestore.instance.collection('users').doc(widget.myUid).collection('blocked').doc(widget.otherUid);
                  try {
                    if (choice == 'unblock') {
                      await ref.delete();
                    } else {
                      await ref.set({'blockedUid': widget.otherUid, 'createdAt': FieldValue.serverTimestamp()});
                    }
                    if (mounted) _showMessage(ar ? (choice == 'block' ? 'تم حظر الرسائل الخاصة' : 'تم إلغاء الحظر') : (choice == 'block' ? 'Private messages blocked' : 'Block removed'));
                  } catch (_) {
                    if (mounted) _showMessage(context.l10n.chatActionFailed);
                  }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'profile', child: Text(ar ? 'الملف الشخصي' : 'Profile')),
                PopupMenuItem(value: blocked ? 'unblock' : 'block', child: Text(ar ? (blocked ? 'إلغاء حظر الرسائل' : 'حظر الرسائل') : (blocked ? 'Unblock messages' : 'Block messages'))),
              ],
            );
          },
        ),
        IconButton(
          icon: Icon(Icons.search),
          tooltip: context.l10n.searchHint,
          onPressed: () => setState(() {
            _searchMode = true;
            _searchController.clear();
          }),
        ),
      ],
    );
  }

  PreferredSizeWidget _searchAppBar() {
    return AppBar(
      title: TextField(
        controller: _searchController,
        autofocus: true,
        style: TextStyle(color: egText),
        cursorColor: egOrange,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: context.l10n.dcSearchHint,
          hintStyle: TextStyle(color: egMuted),
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        IconButton(
          icon: Icon(Icons.close),
          tooltip: context.l10n.dcCloseSearch,
          onPressed: () => setState(() {
            _searchMode = false;
            _searchController.clear();
          }),
        ),
      ],
    );
  }

  Widget _searchResults(List<TextMessageEntity> messages) {
    final results = MessageRules.search(messages, _searchController.text);
    if (_searchController.text.trim().isEmpty) {
      return Center(child: Text(context.l10n.dcSearchPrompt, style: TextStyle(color: egMuted)));
    }
    if (results.isEmpty) {
      return Center(child: Text(context.l10n.dcNoMatches, style: TextStyle(color: egMuted)));
    }
    return ListView.separated(
      padding: EdgeInsets.all(12),
      itemCount: results.length,
      separatorBuilder: (_, __) => Divider(color: egBorder, height: 1),
      itemBuilder: (_, index) {
        final message = results[index];
        final time = message.time == null
            ? ""
            : '${formatDate(context, message.time!.toDate())}, ${formatClock(context, message.time!.toDate())}';
        return ListTile(
          title: Text(message.content ?? "", style: TextStyle(color: egText)),
          subtitle: Text(
            "${message.senderId == widget.myUid ? context.l10n.dcYou : widget.otherName} · $time",
            style: TextStyle(color: egMuted, fontSize: 12),
          ),
        );
      },
    );
  }

  Widget _pinnedBanner(List<TextMessageEntity> messages) {
    final pinned = messages.where((m) => m.pinned).toList();
    if (pinned.isEmpty) return SizedBox.shrink();
    final latest = pinned.last;
    return Container(
      width: double.infinity,
      padding: EdgeInsetsDirectional.fromSTEB(14, 8, 4, 8),
      decoration: BoxDecoration(color: egSurface, border: Border(bottom: BorderSide(color: egBorder))),
      child: Row(
        children: [
          Icon(Icons.push_pin, size: 16, color: egOrange),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              latest.content ?? "",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: egText, fontSize: 13),
            ),
          ),
          if (pinned.length > 1)
            Text("${pinned.length}", style: TextStyle(color: egMuted, fontSize: 12)),
          IconButton(
            icon: Icon(Icons.close, size: 18, color: egMuted),
            tooltip: context.l10n.dcUnpin,
            onPressed: () async {
              final error = await context.read<DirectChatCubit>().togglePin(latest);
              if (error != null) _showError(error);
            },
          ),
        ],
      ),
    );
  }

  Widget _composerContextBar() {
    final isEditing = _editing != null;
    final preview = isEditing ? _editing!.content ?? "" : _replyTo?.content ?? "";
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(14, 6, 4, 6),
      color: egSurface,
      child: Row(
        children: [
          Icon(isEditing ? Icons.edit : Icons.reply, size: 16, color: egOrange),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              "${isEditing ? context.l10n.chatEditingLabel : context.l10n.chatReplyingTo}: $preview",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: egMuted, fontSize: 13),
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 18, color: egMuted),
            onPressed: () => setState(() {
              _replyTo = null;
              _editing = null;
              _controller.clear();
            }),
          ),
        ],
      ),
    );
  }

  Widget _messageList(DirectChatLoaded state) {
    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: state.messages.length,
      itemBuilder: (_, index) => _messageBubble(state.messages[index], state),
    );
  }

  Widget _messageBubble(TextMessageEntity message, DirectChatLoaded state) {
    final isMe = message.senderId == widget.myUid;
    final id = message.messageId ?? "";
    final time = message.time == null ? "" : formatClock(context, message.time!.toDate());
    final textColor = isMe ? Colors.black : egText;
    final subColor = isMe ? Colors.black54 : egMuted;
    final alignment = isMe ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart;

    return Align(
      alignment: alignment,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onLongPress: () => _showActions(message, state),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                decoration: BoxDecoration(
                  color: isMe ? egOrange : egSurface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if ((message.forwardedFrom ?? '').isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(bottom: 4),
                        child: Text(
                          context.l10n.dcForwardedFrom(message.forwardedFrom!),
                          style: TextStyle(color: subColor, fontSize: 11, fontStyle: FontStyle.italic),
                        ),
                      ),
                    if (message.replyTo != null) _replyQuote(message, isMe),
                    if (message.type == 'IMAGE' || message.type == 'AUDIO')
                      MediaMessageContent(
                        type: message.type ?? '',
                        url: message.content ?? '',
                        channelId: DirectChatService.chatIdFor(widget.myUid, widget.otherUid),
                        channelType: 'direct',
                        foreground: textColor,
                        accent: subColor,
                      )
                    else
                      Text(
                        message.content ?? "",
                        style: TextStyle(color: textColor, fontSize: 15, height: 1.35),
                      ),
                    SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (message.pinned) ...[
                          Icon(Icons.push_pin, size: 11, color: subColor),
                          SizedBox(width: 4),
                        ],
                        if (message.edited)
                          Text("${context.l10n.chatEditedLabel} · ", style: TextStyle(color: subColor, fontSize: 11)),
                        Text(time, style: TextStyle(color: subColor, fontSize: 11)),
                        if (isMe) ...[
                          SizedBox(width: 4),
                          _statusIcon(message, id, state),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Match group chat: place the reaction row directly below the
            // bubble and let the parent Column align it to the sender side.
            _directFailedStatus(message, id, state),
            _directReactionBar(message),
          ],
        ),
      ),
    );
  }

  Widget _directFailedStatus(TextMessageEntity message, String id, DirectChatLoaded state) {
    if (message.senderId != widget.myUid || !state.failedIds.contains(id) || id.isEmpty) {
      return SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsetsDirectional.only(top: 2, start: 3, end: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () async {
              final error = await context.read<DirectChatCubit>().retry(id);
              if (error != null) _showError(error);
            },
            child: Padding(
              padding: EdgeInsets.all(3),
              child: Icon(Icons.replay_circle_filled, size: 15, color: egError),
            ),
          ),
          SizedBox(width: 3),
          Text(context.l10n.mediaNotSent, style: TextStyle(color: egError, fontSize: 10)),
        ],
      ),
    );
  }

  CollectionReference<Map<String, dynamic>> _directReactions(String messageId) {
    final chatId = DirectChatService.chatIdFor(widget.myUid, widget.otherUid);
    return FirebaseFirestore.instance.collection('directChats').doc(chatId)
        .collection('messages').doc(messageId).collection('reactions');
  }

  Future<void> _toggleDirectReaction(String messageId, String emoji) async {
    if (messageId.isEmpty) return;
    final ref = _directReactions(messageId).doc(widget.myUid);
    try {
      final current = await ref.get();
      if (current.exists && current.data()?['emoji'] == emoji) {
        await ref.delete();
      } else {
        await ref.set({'uid': widget.myUid, 'emoji': emoji, 'createdAt': FieldValue.serverTimestamp()});
      }
    } catch (_) {
      _showMessage(context.l10n.chatActionFailed);
    }
  }

  void _showDirectReactionPicker(String messageId) {
    if (messageId.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: egSurface,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: Wrap(
            alignment: WrapAlignment.spaceEvenly,
            spacing: 12,
            runSpacing: 12,
            children: _directReactionChoices.map((emoji) => InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: () {
                Navigator.pop(sheetContext);
                _toggleDirectReaction(messageId, emoji);
              },
              child: Padding(padding: EdgeInsets.all(10), child: Text(emoji, style: TextStyle(fontSize: 30))),
            )).toList(),
          ),
        ),
      ),
    );
  }

  Widget _directReactionBar(TextMessageEntity message) {
    final messageId = message.messageId ?? '';
    if (messageId.isEmpty) return SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _directReactions(messageId).snapshots(),
      builder: (context, snapshot) {
        final counts = <String, int>{};
        String? mine;
        for (final doc in snapshot.data?.docs ?? <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
          final emoji = doc.data()['emoji'];
          if (doc.id == widget.myUid && emoji is String) mine = emoji;
          if (emoji is String && _directReactionChoices.contains(emoji)) counts[emoji] = (counts[emoji] ?? 0) + 1;
        }
        return Padding(
          padding: EdgeInsets.only(top: 3),
          child: Wrap(
            spacing: 5,
            runSpacing: 4,
            children: [
              ...counts.entries.map((entry) => InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _toggleDirectReaction(messageId, entry.key),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: mine == entry.key ? egOrange.withOpacity(0.22) : egSurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: mine == entry.key ? egOrange : egBorder),
                  ),
                  child: Text('${entry.key} ${entry.value}', style: TextStyle(color: egText, fontSize: 12)),
                ),
              )),
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                tooltip: 'React',
                icon: Icon(Icons.add_reaction_outlined, size: 19, color: egMuted),
                onPressed: () => _showDirectReactionPicker(messageId),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _replyQuote(TextMessageEntity message, bool isMe) {
    final reply = message.replyTo!;
    final accent = isMe ? Colors.black54 : egOrangeSoft;
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 6),
      padding: EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(
        color: isMe ? Colors.black12 : egBlack,
        border: BorderDirectional(start: BorderSide(color: accent, width: 3)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            reply.senderName ?? "",
            style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w700),
          ),
          Text(
            reply.content ?? "",
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: isMe ? Colors.black87 : egMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _statusIcon(TextMessageEntity message, String id, DirectChatLoaded state) {
    if (state.failedIds.contains(id)) {
      return Icon(Icons.schedule, size: 13, color: egError);
    }
    if (message.pending) {
      return Icon(Icons.schedule, size: 13, color: Colors.black54);
    }
    switch (message.status) {
      case 'READ':
        return Icon(Icons.done_all, size: 14, color: Colors.black);
      case 'DELIVERED':
        return Icon(Icons.done_all, size: 14, color: Colors.black54);
      default:
        return Icon(Icons.done, size: 14, color: Colors.black54);
    }
  }

  void _showActions(TextMessageEntity message, DirectChatLoaded state) {
    final isMine = MessageRules.canEditOrDelete(message, widget.myUid);
    final isText = (message.content ?? "").isNotEmpty;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: egSurface,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.reply, color: egText),
                title: Text(context.l10n.chatReply, style: TextStyle(color: egText)),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  setState(() {
                    _editing = null;
                    _replyTo = ReplyPreview(
                      messageId: message.messageId ?? "",
                      senderName: message.senderId == widget.myUid ? context.l10n.dcYou : widget.otherName,
                      content: message.content,
                    );
                  });
                },
              ),
              if (isText)
                ListTile(
                  leading: Icon(Icons.copy, color: egText),
                  title: Text(context.l10n.chatCopy, style: TextStyle(color: egText)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    Clipboard.setData(ClipboardData(text: message.content ?? ""));
                    _showMessage(context.l10n.chatCopied);
                  },
                ),
              if (isText)
                ListTile(
                  leading: Icon(Icons.forward, color: egText),
                  title: Text(context.l10n.dcForward, style: TextStyle(color: egText)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickForwardTarget(message);
                  },
                ),
              ListTile(
                leading: Icon(message.pinned ? Icons.push_pin_outlined : Icons.push_pin, color: egText),
                title: Text(message.pinned ? context.l10n.dcUnpin : context.l10n.dcPin, style: TextStyle(color: egText)),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  final error = await context.read<DirectChatCubit>().togglePin(message);
                  if (error != null) _showError(error);
                },
              ),
              if (isMine && isText)
                ListTile(
                  leading: Icon(Icons.edit, color: egText),
                  title: Text(context.l10n.chatEdit, style: TextStyle(color: egText)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    setState(() {
                      _replyTo = null;
                      _editing = message;
                      _controller.text = message.content ?? "";
                    });
                  },
                ),
              if (isMine)
                ListTile(
                  leading: Icon(Icons.delete_outline, color: egError),
                  title: Text(context.l10n.chatDelete, style: TextStyle(color: egError)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _confirmDelete(message);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(TextMessageEntity message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: egCharcoal,
        title: Text(context.l10n.chatDeleteTitle, style: TextStyle(color: egText)),
        content: Text(context.l10n.chatDeleteDirectBody, style: TextStyle(color: egMuted)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.cancel, style: TextStyle(color: egMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.chatDelete, style: TextStyle(color: egError)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await context.read<DirectChatCubit>().delete(message);
    if (error != null) _showError(error);
  }

  Future<void> _pickForwardTarget(TextMessageEntity message) async {
    // A message can be forwarded only to the user's friends, not to everybody.
    List<UserEntity> users;
    try {
      users = await FriendService(FirestoreFriendsBackend(FirebaseFirestore.instance))
          .watchFriends(widget.myUid)
          .first
          .timeout(Duration(seconds: 8));
    } catch (_) {
      users = <UserEntity>[];
    }
    if (!mounted) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: egSurface,
      builder: (sheetContext) {
        if (users.isEmpty) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(context.l10n.dcNoOtherUsers, style: TextStyle(color: egMuted)),
            ),
          );
        }
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: EdgeInsets.all(16),
                child: Text(context.l10n.dcForwardTo, style: TextStyle(color: egText, fontWeight: FontWeight.w700)),
              ),
              for (final user in users)
                ListTile(
                  title: Text(user.name, style: TextStyle(color: egText)),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    final error = await context
                        .read<DirectChatCubit>()
                        .forward(message, targetUid: user.uid);
                    if (error != null) {
                      _showError(error);
                    } else if (mounted) {
                      _showMessage(context.l10n.dcForwardedTo(user.name));
                    }
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickAndSendImage() async {
    if (_sending || _recordingVoice) return;
    try {
      final picked = await _mediaPicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 1600,
      );
      if (picked == null || !mounted) return;
      await _sendMediaFile(File(picked.path), 'IMAGE');
    } catch (error) {
      _showMessage(context.l10n.mediaPickFailed(error.toString()));
    }
  }

  Future<void> _toggleVoiceRecording() async {
    if (_sending) return;
    try {
      if (_recordingVoice) {
        final path = await _voiceRecorder.stop();
        if (mounted) setState(() => _recordingVoice = false);
        if (path == null || path.isEmpty || !await File(path).exists()) {
          _showMessage(context.l10n.mediaVoiceNotSaved);
          return;
        }
        setState(() {
          _voicePreviewFile = File(path);
          _voicePreviewPlaying = false;
        });
        return;
      }

      final allowed = await _voiceRecorder.hasPermission();
      if (!allowed) {
        _showMessage(context.l10n.mediaMicPermission);
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/egymt_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _voiceRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (mounted) setState(() => _recordingVoice = true);
    } catch (error) {
      if (mounted) setState(() => _recordingVoice = false);
      _showMessage(context.l10n.mediaRecordFailed(error.toString()));
    }
  }

  Future<void> _toggleVoicePreview() async {
    final file = _voicePreviewFile;
    if (file == null || !await file.exists()) return;
    try {
      if (_voicePreviewPlaying) {
        await _voicePreviewPlayer.pause();
      } else {
        await _voicePreviewPlayer.play(DeviceFileSource(file.path));
      }
    } catch (error) {
      _showMessage(context.l10n.mediaPlaybackFailed(error.toString()));
    }
  }

  Future<void> _discardVoicePreview() async {
    final file = _voicePreviewFile;
    await _voicePreviewPlayer.stop();
    if (mounted) {
      setState(() {
        _voicePreviewFile = null;
        _voicePreviewPlaying = false;
      });
    }
    if (file != null && await file.exists()) {
      try { await file.delete(); } catch (_) {}
    }
  }

  Future<void> _sendVoicePreview() async {
    final file = _voicePreviewFile;
    if (file == null) return;
    final sent = await _sendMediaFile(file, 'AUDIO');
    if (sent) await _discardVoicePreview();
  }

  Future<bool> _sendMediaFile(File file, String type) async {
    if (_sending) return false;
    setState(() => _sending = true);
    try {
      if (await _isBlockedEitherWay()) {
        _showMessage(context.l10n.mediaBlocked);
        return false;
      }
      final chatId = DirectChatService.chatIdFor(widget.myUid, widget.otherUid);
      final url = await StorageProviderRemoteDataSource.uploadChatMedia(
        file: file,
        channelId: chatId,
        channelType: 'direct',
      );
      final error = await context.read<DirectChatCubit>().sendMedia(content: url, type: type, previewText: type == 'IMAGE' ? context.l10n.mediaImagePreview : context.l10n.mediaVoicePreview);
      if (error != null) {
        _showError(error);
      } else {
        _showMessage(type == 'IMAGE' ? context.l10n.mediaImageSent : context.l10n.mediaVoiceSent);
        return true;
      }
      return false;
    } catch (error) {
      _showMessage(context.l10n.mediaSendFailed(error.toString()));
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _blockNotice() {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _myBlockStream,
      builder: (context, mySnap) {
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('users').doc(widget.otherUid).collection('blocked').doc(widget.myUid).snapshots(),
          builder: (context, theirSnap) {
            if (!mySnap.hasData || !theirSnap.hasData) return SizedBox.shrink();
            if (!mySnap.data!.exists && !theirSnap.data!.exists) return SizedBox.shrink();
            final text = mySnap.data!.exists
                ? (ar ? 'أنت حاظر هذا المستخدم. الرسائل الخاصة متوقفة.' : 'You blocked this user. Private messages are disabled.')
                : (ar ? 'هذا المستخدم حظرك. الرسائل الخاصة متوقفة.' : 'This user blocked you. Private messages are disabled.');
            return Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: egError.withOpacity(0.12),
              child: Text(text, style: TextStyle(color: egError, fontSize: 12), textAlign: TextAlign.center),
            );
          },
        );
      },
    );
  }

  Widget _blockNotice() {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _myBlockStream,
      builder: (context, mySnap) {
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('users').doc(widget.otherUid).collection('blocked').doc(widget.myUid).snapshots(),
          builder: (context, theirSnap) {
            if (!mySnap.hasData || !theirSnap.hasData) return SizedBox.shrink();
            if (!mySnap.data!.exists && !theirSnap.data!.exists) return SizedBox.shrink();
            final text = mySnap.data!.exists
                ? (ar ? 'أنت حاظر هذا المستخدم. الرسائل الخاصة متوقفة.' : 'You blocked this user. Private messages are disabled.')
                : (ar ? 'هذا المستخدم حظرك. الرسائل الخاصة متوقفة.' : 'This user blocked you. Private messages are disabled.');
            return Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: egError.withOpacity(0.12),
              child: Text(text, style: TextStyle(color: egError, fontSize: 12), textAlign: TextAlign.center),
            );
          },
        );
      },
    );
  }

  Widget _composer() {
    final previewFile = _voicePreviewFile;
    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.fromLTRB(12, 8, 12, 12),
        decoration: BoxDecoration(
          color: egBlack,
          border: Border(top: BorderSide(color: egBorder)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: context.l10n.mediaImageLabel,
              onPressed: _sending || _recordingVoice || previewFile != null || _editing != null ? null : _pickAndSendImage,
              icon: Icon(Icons.image_outlined, color: egOrange),
            ),
            if (previewFile == null)
              IconButton(
                tooltip: _recordingVoice ? context.l10n.mediaVoiceStopLabel : context.l10n.mediaVoiceRecordLabel,
                onPressed: _sending || _editing != null ? null : _toggleVoiceRecording,
                icon: Icon(_recordingVoice ? Icons.stop_circle : Icons.mic_none,
                    color: _recordingVoice ? egError : egOrange),
              ),
            if (previewFile != null)
              Expanded(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: egSurface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: egBorder),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: _sending ? null : _toggleVoicePreview,
                        icon: Icon(_voicePreviewPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                            color: egOrange, size: 30),
                      ),
                      Expanded(child: SizedBox.shrink()),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: _sending ? null : _discardVoicePreview,
                        icon: Icon(Icons.close, color: egMuted),
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: egSurface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: egBorder),
                  ),
                  child: TextField(
                    controller: _controller,
                    enabled: !_sending && !_recordingVoice,
                    maxLines: null,
                    minLines: 1,
                    cursorColor: egOrange,
                    style: TextStyle(color: egText, fontSize: 15),
                    onChanged: _onTextChanged,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: _editing != null ? context.l10n.chatEditMessageHint : context.l10n.chatTypeMessage,
                      hintStyle: TextStyle(color: egMuted),
                      contentPadding: EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ),
            SizedBox(width: 8),
            IconButton(
              tooltip: previewFile != null ? 'إرسال التسجيل' : context.l10n.chatSend,
              icon: Icon(Icons.send_rounded, color: egOrange),
              onPressed: _sending
                  ? null
                  : (previewFile != null ? _sendVoicePreview : _submit),
            ),
          ],
        ),
      ),
    );
  }

}
