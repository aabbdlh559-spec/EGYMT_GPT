import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:equatable/equatable.dart';
import 'package:self_host_group_chat_app/features/data/direct_chat/direct_chat_errors.dart';
import 'package:self_host_group_chat_app/features/data/direct_chat/direct_chat_service.dart';
import 'package:self_host_group_chat_app/features/data/notifications/egymt_push_sender.dart';
import 'package:self_host_group_chat_app/features/data/direct_chat/message_rules.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';

abstract class DirectChatState extends Equatable {
  const DirectChatState();

  @override
  List<Object?> get props => [];
}

class DirectChatLoading extends DirectChatState {}

class DirectChatLoaded extends DirectChatState {
  final String chatId;
  final List<TextMessageEntity> messages;
  final bool otherTyping;

  /// Ids of our own messages whose write timed out. They are still queued and
  /// can be retried with the same id.
  final Set<String> failedIds;

  const DirectChatLoaded({
    required this.chatId,
    required this.messages,
    required this.otherTyping,
    required this.failedIds,
  });

  @override
  List<Object?> get props => [chatId, messages, otherTyping, failedIds];
}

class DirectChatFailure extends DirectChatState {
  final DirectChatError reason;

  const DirectChatFailure(this.reason);

  @override
  List<Object?> get props => [reason];
}

/// Everything needed to write one of our messages again with the same id.
class _Outgoing {
  final String messageId;
  final String content;
  final Timestamp time;
  final ReplyPreview? replyTo;

  const _Outgoing({
    required this.messageId,
    required this.content,
    required this.time,
    this.replyTo,
  });
}

/// Opens one private chat between [myUid] and [otherUid] and handles its live state.
class DirectChatCubit extends Cubit<DirectChatState> {
  final DirectChatService service;
  final String myUid;
  final String myName;
  final String otherUid;

  StreamSubscription<List<TextMessageEntity>>? _messagesSubscription;
  StreamSubscription<bool>? _typingSubscription;
  String? _chatId;

  List<TextMessageEntity> _messages = <TextMessageEntity>[];
  bool _otherTyping = false;
  final Map<String, _Outgoing> _outbox = <String, _Outgoing>{};
  final Set<String> _failed = <String>{};
  final Set<String> _acking = <String>{};
  final Set<String> _pushRequestedIds = <String>{};

  DirectChatCubit({
    required this.service,
    required this.myUid,
    required this.myName,
    required this.otherUid,
  }) : super(DirectChatLoading());

  String? get chatId => _chatId;

  Future<void> open() async {
    emit(DirectChatLoading());
    try {
      final chatId = await service.openChat(myUid: myUid, otherUid: otherUid);
      _chatId = chatId;

      await _messagesSubscription?.cancel();
      _messagesSubscription = service.messages(chatId).listen(
        (messages) {
          _messages = messages;
          for (final message in messages) {
            final id = message.messageId;
            if (id != null && _outbox.containsKey(id) && !message.pending) {
              _dispatchPushOnce(chatId, id);
            }
          }
          _reconcileOutbox(messages);
          _acknowledgeIncoming(messages);
          _emitLoaded();
        },
        onError: (Object error) {
          print("Direct chat stream failed: $error");
          if (!isClosed) emit(DirectChatFailure(DirectChatError.loadFailed));
        },
      );

      await _typingSubscription?.cancel();
      _typingSubscription = service
          .typingStream(chatId: chatId, otherUid: otherUid)
          .listen((typing) {
        _otherTyping = typing;
        _emitLoaded();
      }, onError: (Object error) {
        print("Typing stream failed: $error");
      });
    } catch (error) {
      print("Opening direct chat failed: $error");
      if (!isClosed) emit(DirectChatFailure(DirectChatError.openFailed));
    }
  }

  /// Sends a text message. Returns null when the message was accepted locally,
  /// or an error to show. A timed-out write is kept and can be retried.
  Future<DirectChatError?> send(String text, {ReplyPreview? replyTo}) async {
    final chatId = _chatId;
    if (chatId == null) return DirectChatError.notReady;
    final content = text.trim();
    if (content.isEmpty) return null;

    final outgoing = _Outgoing(
      messageId: service.newMessageId(chatId),
      content: content,
      time: Timestamp.now(),
      replyTo: replyTo,
    );
    _outbox[outgoing.messageId] = outgoing;
    setTyping(false);
    _emitLoaded();
    // Firestore stores the write locally and syncs it when connectivity returns.
    // Do not keep the composer waiting for the server acknowledgement.
    unawaited(_write(chatId, outgoing));
    return null;
  }

  /// Sends media after it has been uploaded to shared storage.
  Future<DirectChatError?> sendMedia({
    required String content,
    required String type,
    required String previewText,
  }) async {
    final chatId = _chatId;
    if (chatId == null) return DirectChatError.notReady;
    if (content.trim().isEmpty || !['IMAGE', 'AUDIO'].contains(type)) {
      return DirectChatError.sendFailed;
    }
    final messageId = service.newMessageId(chatId);
    try {
      await service.sendMedia(
        chatId: chatId,
        messageId: messageId,
        senderId: myUid,
        senderName: myName,
        content: content,
        type: type,
        previewText: previewText,
        time: Timestamp.now(),
      );
      _dispatchPushOnce(chatId, messageId);
      setTyping(false);
      return null;
    } catch (error) {
      print('Sending direct media failed: $error');
      if (error is FirebaseException && error.code == 'permission-denied') {
        return DirectChatError.blocked;
      }
      return DirectChatError.sendFailed;
    }
  }

  /// Retries the same document id, avoiding duplicate messages.
  Future<DirectChatError?> retry(String messageId) async {
    final chatId = _chatId;
    final outgoing = _outbox[messageId];
    if (chatId == null || outgoing == null) return DirectChatError.cannotResend;
    _failed.remove(messageId);
    _emitLoaded();
    unawaited(_write(chatId, outgoing));
    return null;
  }

  Future<DirectChatError?> _write(String chatId, _Outgoing outgoing) async {
    _failed.remove(outgoing.messageId);
    _emitLoaded();
    try {
      await service.sendText(
        chatId: chatId,
        messageId: outgoing.messageId,
        senderId: myUid,
        senderName: myName,
        content: outgoing.content,
        time: outgoing.time,
        replyTo: outgoing.replyTo,
      );
      _dispatchPushOnce(chatId, outgoing.messageId);
      return null;
    } on TimeoutException {
      // A timeout is not a failure: Firestore still owns the offline queued write.
      // Keep the clock/pending state and let Firestore retry on reconnect.
      _emitLoaded();
      return null;
    } catch (error) {
      print("Sending direct message failed: $error");
      // Keep the local copy visible and let the user retry it explicitly.
      _failed.add(outgoing.messageId);
      _emitLoaded();
      return null;
    }
  }

  void _dispatchPushOnce(String chatId, String messageId) {
    if (!_pushRequestedIds.add(messageId)) return;
    unawaited(EgymtPushSender.dispatchMessage(
      channelType: 'direct', channelId: chatId, messageId: messageId,
    ));
  }

  Future<DirectChatError?> edit(TextMessageEntity message, String newText) async {
    final chatId = _chatId;
    final id = message.messageId;
    if (chatId == null || id == null) return DirectChatError.notReady;
    if (!MessageRules.canEditOrDelete(message, myUid)) {
      return DirectChatError.editOwnOnly;
    }
    final content = newText.trim();
    if (content.isEmpty) return DirectChatError.emptyMessage;
    try {
      await service.editMessage(chatId: chatId, messageId: id, newContent: content);
      return null;
    } catch (error) {
      print("Editing message failed: $error");
      return DirectChatError.editFailed;
    }
  }

  Future<DirectChatError?> delete(TextMessageEntity message) async {
    final chatId = _chatId;
    final id = message.messageId;
    if (chatId == null || id == null) return DirectChatError.notReady;
    if (!MessageRules.canEditOrDelete(message, myUid)) {
      return DirectChatError.deleteOwnOnly;
    }
    try {
      await service.deleteMessage(chatId: chatId, messageId: id);
      _outbox.remove(id);
      _failed.remove(id);
      return null;
    } catch (error) {
      print("Deleting message failed: $error");
      return DirectChatError.deleteFailed;
    }
  }

  Future<DirectChatError?> togglePin(TextMessageEntity message) async {
    final chatId = _chatId;
    final id = message.messageId;
    if (chatId == null || id == null) return DirectChatError.notReady;
    try {
      await service.setPinned(
        chatId: chatId,
        messageId: id,
        pinned: !message.pinned,
        byUid: myUid,
      );
      return null;
    } catch (error) {
      print("Pinning message failed: $error");
      return DirectChatError.pinFailed;
    }
  }

  /// Copies a message to another user's direct chat, marked as forwarded.
  Future<DirectChatError?> forward(
    TextMessageEntity message, {
    required String targetUid,
  }) async {
    final content = message.content;
    if (content == null || content.trim().isEmpty) return DirectChatError.nothingToForward;
    if (targetUid == myUid) return DirectChatError.forwardToSelf;
    try {
      final targetChatId = await service.openChat(myUid: myUid, otherUid: targetUid);
      await service.sendText(
        chatId: targetChatId,
        messageId: service.newMessageId(targetChatId),
        senderId: myUid,
        senderName: myName,
        content: content,
        time: Timestamp.now(),
        forwardedFrom: message.senderName ?? "",
      );
      return null;
    } catch (error) {
      print("Forwarding message failed: $error");
      return DirectChatError.forwardFailed;
    }
  }

  /// Shows that this user is typing. Called on text changes, and with false on send or leave.
  void setTyping(bool isTyping) {
    final chatId = _chatId;
    if (chatId == null) return;
    service.setTyping(chatId: chatId, uid: myUid, isTyping: isTyping).catchError((Object error) {
      print("Typing update failed: $error");
    });
  }

  void _reconcileOutbox(List<TextMessageEntity> messages) {
    for (final message in messages) {
      final id = message.messageId;
      if (id == null || message.senderId != myUid) continue;
      if (!message.pending) {
        _outbox.remove(id);
        _failed.remove(id);
      }
    }
  }

  /// Marks incoming messages as delivered, then read, while this chat is open.
  void _acknowledgeIncoming(List<TextMessageEntity> messages) {
    final chatId = _chatId;
    if (chatId == null) return;
    for (final message in messages) {
      final id = message.messageId;
      if (id == null) continue;
      if (MessageRules.needsDeliveryAck(message, myUid)) {
        _ack(chatId, id, 'DELIVERED');
      } else if (MessageRules.needsReadAck(message, myUid)) {
        _ack(chatId, id, 'READ');
      }
    }
  }

  void _ack(String chatId, String messageId, String status) {
    final key = '$messageId:$status';
    if (!_acking.add(key)) return;
    service
        .markStatus(chatId: chatId, messageId: messageId, status: status)
        .catchError((Object error) {
      print("Status update failed: $error");
      _acking.remove(key);
    });
  }

  void _emitLoaded() {
    final chatId = _chatId;
    if (isClosed || chatId == null) return;
    final merged = List<TextMessageEntity>.from(_messages);
    final visibleIds = merged.map((m) => m.messageId).whereType<String>().toSet();
    for (final entry in _outbox.entries) {
      if (visibleIds.contains(entry.key)) continue;
      final outgoing = entry.value;
      merged.add(TextMessageEntity(
        messageId: outgoing.messageId,
        senderId: myUid,
        senderName: myName,
        content: outgoing.content,
        type: 'TEXT',
        time: outgoing.time,
        replyTo: outgoing.replyTo,
        pending: !_failed.contains(entry.key),
      ));
    }
    merged.sort((a, b) => (a.time?.millisecondsSinceEpoch ?? 0)
        .compareTo(b.time?.millisecondsSinceEpoch ?? 0));
    emit(DirectChatLoaded(
      chatId: chatId,
      messages: List<TextMessageEntity>.unmodifiable(merged),
      otherTyping: _otherTyping,
      failedIds: Set<String>.unmodifiable(_failed),
    ));
  }

  @override
  Future<void> close() async {
    setTyping(false);
    await _messagesSubscription?.cancel();
    await _typingSubscription?.cancel();
    return super.close();
  }
}
