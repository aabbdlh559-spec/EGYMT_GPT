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
import 'package:self_host_group_chat_app/features/data/notifications/egymt_active_chat.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_capabilities.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_permissions.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/single_chat_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/chat/chat_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/group/group_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/group_management_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/user_profile_navigation.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/media_message_content.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

class SingleChatPage extends StatefulWidget {
  final SingleChatEntity singleChatEntity;
  const SingleChatPage({Key? key, required this.singleChatEntity}) : super(key: key);

  @override
  _SingleChatPageState createState() => _SingleChatPageState();
}

class _SingleChatPageState extends State<SingleChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  ReplyPreview? _replyTo;
  TextMessageEntity? _editing;
  bool _sending = false;
  bool _recordingVoice = false;
  File? _voicePreviewFile;
  bool _voicePreviewPlaying = false;
  final AudioPlayer _voicePreviewPlayer = AudioPlayer();
  StreamSubscription<PlayerState>? _voicePreviewStateSubscription;
  final ImagePicker _mediaPicker = ImagePicker();
  final AudioRecorder _voiceRecorder = AudioRecorder();
  final Map<String, Stream<DocumentSnapshot<Map<String, dynamic>>>> _memberProfileStreams = {};

  @override
  void initState() {
    super.initState();
    EgymtActiveChat.set(
      channelType: 'group', channelId: widget.singleChatEntity.groupId,
    );
    _messageController.addListener(_onComposerChanged);
    context.read<ChatCubit>().getMessages(channelId: widget.singleChatEntity.groupId);
    _voicePreviewStateSubscription = _voicePreviewPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() => _voicePreviewPlaying = state == PlayerState.playing);
    });
  }

  void _onComposerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    EgymtActiveChat.clear(
      channelType: 'group', channelId: widget.singleChatEntity.groupId,
    );
    _messageController.removeListener(_onComposerChanged);
    _messageController.dispose();
    _scrollController.dispose();
    _voicePreviewStateSubscription?.cancel();
    unawaited(_voicePreviewPlayer.dispose());
    unawaited(_voiceRecorder.dispose());
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.singleChatEntity.groupName),
        actions: [
          IconButton(
            tooltip: context.l10n.groupSettingsTooltip,
            icon: Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => GroupManagementPage(
                  groupId: widget.singleChatEntity.groupId,
                  currentUid: widget.singleChatEntity.uid,
                ),
              ));
            },
          ),
        ],
      ),
      body: BlocBuilder<ChatCubit, ChatState>(
        builder: (context, chatState) {
          if (chatState is ChatLoaded) {
            return Column(
              children: [
                Expanded(child: _messagesListWidget(chatState)),
                if (_replyTo != null || _editing != null) _composerContextBar(),
                _sendMessageTextField(),
              ],
            );
          }

          if (chatState is ChatFailure) {
            return loadErrorView(context.l10n.chatLoadFailed);
          }

          return Center(
            child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(egOrange)),
          );
        },
      ),
    );
  }

  Widget _composerContextBar() {
    final editing = _editing != null;
    final preview = editing ? (_editing!.content ?? "") : (_replyTo?.content ?? "");
    return Container(
      width: double.infinity,
      padding: EdgeInsetsDirectional.fromSTEB(14, 7, 6, 7),
      decoration: BoxDecoration(
        color: egSurface,
        border: Border(top: BorderSide(color: egBorder)),
      ),
      child: Row(
        children: [
          Icon(editing ? Icons.edit : Icons.reply, color: egOrange, size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              "${editing ? context.l10n.chatEditingLabel : context.l10n.chatReplyingTo}: $preview",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: egMuted, fontSize: 13),
            ),
          ),
          IconButton(
            tooltip: context.l10n.cancel,
            icon: Icon(Icons.close, color: egMuted, size: 18),
            onPressed: () => setState(() {
              _replyTo = null;
              _editing = null;
              _messageController.clear();
            }),
          ),
        ],
      ),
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
      final channelId = widget.singleChatEntity.groupId;
      final url = await StorageProviderRemoteDataSource.uploadChatMedia(
        file: file,
        channelId: channelId,
        channelType: 'group',
      );
      final messageId = FirebaseFirestore.instance
          .collection('groupChatChannel')
          .doc(channelId)
          .collection('messages')
          .doc()
          .id;
      final error = await context.read<ChatCubit>().sendTextMessage(
        channelId: channelId,
        textMessageEntity: TextMessageEntity(
          messageId: messageId,
          time: Timestamp.now(),
          senderId: widget.singleChatEntity.uid,
          senderName: widget.singleChatEntity.username,
          content: url,
          type: type,
        ),
      );
      if (error != null) throw StateError(error);
      unawaited(context.read<GroupCubit>().updateGroup(
        groupEntity: GroupEntity(
          groupId: channelId,
          lastMessage: type == 'IMAGE' ? context.l10n.mediaImagePreview : context.l10n.mediaVoicePreview,
          creationTime: Timestamp.now(),
        ),
      ));
      _showMessage(type == 'IMAGE' ? context.l10n.mediaImageQueued : context.l10n.mediaVoiceQueued);
      return true;
    } catch (error) {
      _showMessage(context.l10n.mediaSendFailed(error.toString()));
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _sendMessageTextField() {
    final hasText = _messageController.text.trim().isNotEmpty;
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
              onPressed: _sending || _recordingVoice || previewFile != null ? null : _pickAndSendImage,
              icon: Icon(Icons.image_outlined, color: egOrange),
            ),
            if (previewFile == null)
              IconButton(
                tooltip: _recordingVoice ? context.l10n.mediaVoiceStopLabel : context.l10n.mediaVoiceRecordLabel,
                onPressed: _sending ? null : _toggleVoiceRecording,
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
                    controller: _messageController,
                    enabled: !_sending && !_recordingVoice,
                    maxLines: null,
                    minLines: 1,
                    cursorColor: egOrange,
                    style: TextStyle(color: egText, fontSize: 15),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: _editing == null ? context.l10n.chatTypeMessage : context.l10n.chatEditMessageHint,
                      hintStyle: TextStyle(color: egMuted),
                      contentPadding: EdgeInsets.symmetric(vertical: 13),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
              ),
            SizedBox(width: 8),
            GestureDetector(
              onTap: _sending
                  ? null
                  : (previewFile != null ? _sendVoicePreview : (!hasText ? null : _sendMessage)),
              child: AnimatedContainer(
                duration: Duration(milliseconds: 200),
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: (previewFile != null || hasText) && !_sending ? egOrange : egSurface,
                  shape: BoxShape.circle,
                ),
                child: _sending
                    ? Padding(
                        padding: EdgeInsets.all(13),
                        child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(egOrange)),
                      )
                    : Icon(
                        previewFile != null ? Icons.send_rounded : (_editing == null ? Icons.send_rounded : Icons.check),
                        color: (previewFile != null || hasText) ? Colors.black : egMuted,
                        size: 20,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _sending) return;

    // Check the current group announcement/read-only mode before attempting a send.
    // Firestore rules also enforce this so the client check is only UX.
    try {
      final db = FirebaseFirestore.instance;
      final groupSnapshot = await db.collection('groups').doc(widget.singleChatEntity.groupId).get();
      final groupData = groupSnapshot.data();
      if (groupData?['readOnly'] == true) {
        final memberSnapshot = await db.collection('groupChatChannel')
            .doc(widget.singleChatEntity.groupId).collection('members')
            .doc(widget.singleChatEntity.uid).get();
        final role = memberSnapshot.data()?['role'] as String? ?? 'member';
        final owner = groupData?['uid'] == widget.singleChatEntity.uid;
        if (!owner && role != 'moderator') {
          _showMessage(context.l10n.gmReadOnlyCannotSend);
          return;
        }
      }
    } catch (error) {
      // If the device is offline, the cached read may not be available.
      // Attempt the message write anyway; Firestore Rules remain authoritative.
      print("Group send pre-check unavailable; attempting queued write: $error");
    }

    setState(() => _sending = true);
    final chat = context.read<ChatCubit>();
    String? error;
    final editing = _editing;

    if (editing != null) {
      final id = editing.messageId;
      if (id == null || id.isEmpty) {
        error = context.l10n.chatMissingId;
      } else {
        error = await chat.editMessage(
          channelId: widget.singleChatEntity.groupId,
          messageId: id,
          content: text,
        );
      }
    } else {
      error = await chat.sendTextMessage(
        textMessageEntity: TextMessageEntity(
          messageId: FirebaseFirestore.instance
              .collection('groupChatChannel')
              .doc(widget.singleChatEntity.groupId)
              .collection('messages')
              .doc()
              .id,
          time: Timestamp.now(),
          senderId: widget.singleChatEntity.uid,
          content: text,
          senderName: widget.singleChatEntity.username,
          type: "TEXT",
          replyTo: _replyTo,
        ),
        channelId: widget.singleChatEntity.groupId,
      );

      if (error == null) {
        unawaited(context.read<GroupCubit>().updateGroup(
          groupEntity: GroupEntity(
            groupId: widget.singleChatEntity.groupId,
            lastMessage: text,
            creationTime: Timestamp.now(),
          ),
        ));
      }
    }

    if (!mounted) return;
    setState(() {
      _sending = false;
      if (error == null) {
        _messageController.clear();
        _replyTo = null;
        _editing = null;
      }
    });
    if (error != null) _showMessage(context.l10n.chatActionFailed);
  }

  Widget _messagesListWidget(ChatLoaded state) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });

    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: state.messages.length,
      itemBuilder: (_, index) => _messageBubble(state.messages[index], state),
    );
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> _memberProfileStream(String uid) {
    return _memberProfileStreams.putIfAbsent(
      uid,
      () => FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
    );
  }

  Widget _memberSenderHeader(TextMessageEntity message, bool isMe) {
    final senderUid = (message.senderId ?? '').trim();
    final fallbackName = (message.senderName ?? '').trim();
    if (senderUid.isEmpty) {
      if (fallbackName.isEmpty) return SizedBox.shrink();
      return Padding(
        padding: EdgeInsetsDirectional.only(bottom: 4, start: 4, end: 4),
        child: Text(
          fallbackName,
          style: TextStyle(color: egOrangeSoft, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      );
    }

    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: 4, start: 2, end: 2),
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _memberProfileStream(senderUid),
        builder: (context, snapshot) {
          // Do not briefly render an old avatarIndex from Firestore's local cache.
          // Wait for the server-confirmed profile so every message uses the same current avatar.
          final data = snapshot.data?.metadata.isFromCache == true
              ? null
              : snapshot.data?.data();
          final name = (data?['name'] as String? ?? '').trim();
          final profileUrl = data?['profileUrl'] as String?;
          final avatarIndex = data?['avatarIndex'] is int ? data!['avatarIndex'] as int : null;
          final displayName = name.isEmpty
              ? (fallbackName.isEmpty ? context.l10n.unnamedUser : fallbackName)
              : name;
          return InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => openUserProfile(context: context, profileUid: senderUid, currentUid: widget.singleChatEntity.uid),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
              children: [
                EgymtAvatar(imageUrl: profileUrl, avatarIndex: avatarIndex, cacheKey: senderUid, size: 28),
                SizedBox(width: 7),
                Flexible(
                  child: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: egOrangeSoft, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static const List<String> _reactionChoices = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

  CollectionReference<Map<String, dynamic>> _messageReactions(String messageId) {
    return FirebaseFirestore.instance
        .collection('groupChatChannel')
        .doc(widget.singleChatEntity.groupId)
        .collection('messages')
        .doc(messageId)
        .collection('reactions');
  }

  Future<void> _toggleReaction(String messageId, String emoji) async {
    if (messageId.isEmpty) return;
    final ref = _messageReactions(messageId).doc(widget.singleChatEntity.uid);
    try {
      final current = await ref.get();
      if (current.exists && current.data()?['emoji'] == emoji) {
        await ref.delete();
      } else {
        await ref.set({
          'uid': widget.singleChatEntity.uid,
          'emoji': emoji,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {
      _showMessage(context.l10n.chatActionFailed);
    }
  }

  void _showReactionPicker(TextMessageEntity message) {
    final messageId = message.messageId;
    if (messageId == null || messageId.isEmpty) {
      _showMessage(context.l10n.chatMissingId);
      return;
    }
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
            children: _reactionChoices.map((emoji) => InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: () {
                Navigator.pop(sheetContext);
                _toggleReaction(messageId, emoji);
              },
              child: Padding(
                padding: EdgeInsets.all(10),
                child: Text(emoji, style: TextStyle(fontSize: 30)),
              ),
            )).toList(),
          ),
        ),
      ),
    );
  }

  Widget _groupDeliveryStatus(TextMessageEntity message, ChatLoaded state) {
    if (message.senderId != widget.singleChatEntity.uid) return SizedBox.shrink();
    final id = message.messageId ?? '';
    if (id.isEmpty) return SizedBox.shrink();
    if (state.failedMessageIds.contains(id)) {
      return Padding(
        padding: EdgeInsetsDirectional.only(top: 2, start: 3, end: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => context.read<ChatCubit>().retryMessage(id),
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
    if (message.pending) {
      return Padding(
        padding: EdgeInsetsDirectional.only(top: 2, start: 3, end: 3),
        child: Icon(Icons.schedule, size: 13, color: egMuted),
      );
    }
    return SizedBox.shrink();
  }

  Widget _messageReactionBar(TextMessageEntity message) {
    final messageId = message.messageId;
    if (messageId == null || messageId.isEmpty) return SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _messageReactions(messageId).snapshots(),
      builder: (context, snapshot) {
        final counts = <String, int>{};
        String? mine;
        for (final doc in snapshot.data?.docs ?? <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
          final emoji = doc.data()['emoji'];
          if (doc.id == widget.singleChatEntity.uid && emoji is String) mine = emoji;
          if (emoji is String && _reactionChoices.contains(emoji)) {
            counts[emoji] = (counts[emoji] ?? 0) + 1;
          }
        }
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
          child: Padding(
            padding: EdgeInsetsDirectional.only(top: 3, start: 2, end: 2),
            child: Wrap(
              spacing: 5,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ...counts.entries.map((entry) {
                  final selected = mine == entry.key;
                  return InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => _toggleReaction(messageId, entry.key),
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: selected ? egOrange.withOpacity(0.22) : egSurface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: selected ? egOrange : egBorder),
                      ),
                      child: Text(
                        '${entry.key} ${entry.value}',
                        style: TextStyle(color: egText, fontSize: 12),
                      ),
                    ),
                  );
                }),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  constraints: BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  tooltip: 'React',
                  icon: Icon(Icons.add_reaction_outlined, size: 19, color: egMuted),
                  onPressed: () => _showReactionPicker(message),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _messageBubble(TextMessageEntity message, ChatLoaded state) {
    final isMe = message.senderId == widget.singleChatEntity.uid;
    final text = message.content ?? "";
    final time = message.time == null ? "" : formatClock(context, message.time!.toDate());
    final maxWidth = MediaQuery.of(context).size.width * 0.75;

    return Align(
      alignment: isMe ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onLongPress: () => _showMessageActions(message),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              _memberSenderHeader(message, isMe),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isMe ? egOrange : egSurface,
                    borderRadius: BorderRadiusDirectional.only(
                      topStart: Radius.circular(16),
                      topEnd: Radius.circular(16),
                      bottomStart: Radius.circular(isMe ? 16 : 4),
                      bottomEnd: Radius.circular(isMe ? 4 : 16),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (message.replyTo != null) _replyQuote(message.replyTo!, isMe),
                      if (message.type == 'IMAGE' || message.type == 'AUDIO')
                        MediaMessageContent(
                          type: message.type ?? '',
                          url: text,
                          channelId: widget.singleChatEntity.groupId,
                          channelType: 'group',
                          foreground: isMe ? Colors.black : egText,
                          accent: isMe ? Colors.black : egOrange,
                        )
                      else
                        Text(
                          text,
                          style: TextStyle(color: isMe ? Colors.black : egText, fontSize: 15, height: 1.35),
                        ),
                      SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (message.edited)
                            Text("${context.l10n.chatEditedLabel} · ", style: TextStyle(color: isMe ? Colors.black54 : egMuted, fontSize: 11)),
                          Text(
                            time,
                            style: TextStyle(color: isMe ? Colors.black54 : egMuted, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              _groupDeliveryStatus(message, state),
              _messageReactionBar(message),
            ],
          ),
        ),
      ),
    );
  }

  Widget _replyQuote(ReplyPreview reply, bool isMe) {
    final accent = isMe ? Colors.black54 : egOrangeSoft;
    final sender = (reply.senderName ?? "").trim();
    final quotedText = (reply.content ?? "").trim();
    // Never render an empty quote card: old/unsupported messages may not have
    // a stored text snapshot, so show an explicit fallback instead.
    final displaySender = sender.isNotEmpty ? sender : context.l10n.chatReply;
    final displayContent = quotedText.isNotEmpty
        ? quotedText
        : context.l10n.chatReplyUnavailable;
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 7),
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: isMe ? Colors.black12 : egBlack,
        border: BorderDirectional(start: BorderSide(color: accent, width: 3)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(displaySender, style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w700)),
          SizedBox(height: 2),
          Text(
            displayContent,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: isMe ? Colors.black87 : egMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Future<void> _showMessageActions(TextMessageEntity message) async {
    final isMine = message.senderId == widget.singleChatEntity.uid;
    const policy = GroupActionPolicy();
    var canModerate = false;
    try {
      // The published rules refuse deleting group messages, so the role lookup is
      // only needed when deleting is allowed at all.
      if (policy.deletesMessages) {
        final member = await FirebaseFirestore.instance
            .collection('groupChatChannel')
            .doc(widget.singleChatEntity.groupId)
            .collection('members')
            .doc(widget.singleChatEntity.uid)
            .get();
        final role = member.data()?['role'];
        canModerate = GroupPermissions.isModeratorRole(role is String ? role : 'member');
      }
    } catch (_) {
      // The sender can still manage their own message if the role lookup fails.
    }
    if (!mounted) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: egSurface,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if ((message.content ?? "").isNotEmpty)
              ListTile(
                leading: Icon(Icons.copy, color: egText),
                title: Text(context.l10n.chatCopy, style: TextStyle(color: egText)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Clipboard.setData(ClipboardData(text: message.content ?? ""));
                  _showMessage(context.l10n.chatCopied);
                },
              ),
            ListTile(
              leading: Icon(Icons.reply, color: egText),
              title: Text(context.l10n.chatReply, style: TextStyle(color: egText)),
              onTap: () {
                Navigator.pop(sheetContext);
                setState(() {
                  _editing = null;
                  _replyTo = ReplyPreview(
                    messageId: message.messageId ?? "",
                    senderName: message.senderName ?? (isMine ? widget.singleChatEntity.username : ""),
                    content: message.content,
                  );
                });
              },
            ),
            if (policy.canEditMessage(isMine: isMine))
              ListTile(
                leading: Icon(Icons.edit, color: egText),
                title: Text(context.l10n.chatEdit, style: TextStyle(color: egText)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  setState(() {
                    _replyTo = null;
                    _editing = message;
                    _messageController.text = message.content ?? "";
                  });
                },
              ),
            if (policy.canDeleteMessage(isMine: isMine, isModerator: canModerate))
              ListTile(
                leading: Icon(Icons.delete_outline, color: egError),
                title: Text(context.l10n.chatDelete, style: TextStyle(color: egError)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _confirmDelete(message);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(TextMessageEntity message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: egCharcoal,
        title: Text(context.l10n.chatDeleteTitle, style: TextStyle(color: egText)),
        content: Text(context.l10n.chatDeleteGroupBody, style: TextStyle(color: egMuted)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.cancel, style: TextStyle(color: egMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.l10n.chatDelete, style: TextStyle(color: egError)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final id = message.messageId;
    if (id == null || id.isEmpty) {
      _showMessage(context.l10n.chatMissingId);
      return;
    }
    final error = await context.read<ChatCubit>().deleteMessage(
      channelId: widget.singleChatEntity.groupId,
      messageId: id,
    );
    if (error != null) _showMessage(context.l10n.chatActionFailed);
  }
}
