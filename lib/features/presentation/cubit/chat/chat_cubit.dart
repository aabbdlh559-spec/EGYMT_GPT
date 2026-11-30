import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';
import 'package:self_host_group_chat_app/features/data/notifications/egymt_push_sender.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/get_messages_usecase.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/send_text_message_usecase.dart';
import 'package:self_host_group_chat_app/features/domain/repositories/firebase_repository.dart';

part 'chat_state.dart';

class _GroupOutgoing {
  final String channelId;
  final TextMessageEntity message;
  const _GroupOutgoing(this.channelId, this.message);
}

class ChatCubit extends Cubit<ChatState> {
  final SendTextMessageUseCase sendTextMessageUseCase;
  final GetMessageUseCase getMessageUseCase;
  final FirebaseRepository repository;
  StreamSubscription<List<TextMessageEntity>>? _messagesSubscription;

  String? _currentChannelId;
  List<TextMessageEntity> _serverMessages = <TextMessageEntity>[];
  final Map<String, _GroupOutgoing> _outbox = <String, _GroupOutgoing>{};
  final Set<String> _failedIds = <String>{};
  final Set<String> _pushRequestedIds = <String>{};

  ChatCubit({required this.getMessageUseCase, required this.sendTextMessageUseCase, required this.repository})
      : super(ChatInitial());

  Future<void> getMessages({required String channelId}) async {
    _currentChannelId = channelId;
    _serverMessages = <TextMessageEntity>[];
    emit(ChatLoading());
    await _messagesSubscription?.cancel();
    _messagesSubscription = getMessageUseCase.call(channelId).listen(
      (messages) {
        _serverMessages = messages;
        for (final message in messages) {
          final id = message.messageId;
          if (id != null && _outbox.containsKey(id) && !message.pending) {
            _dispatchPushOnce(_currentChannelId!, id);
          }
          final id = message.messageId;
          if (id != null && id.isNotEmpty && !message.pending) {
            _outbox.remove(id);
            _failedIds.remove(id);
          }
        }
        _emitLoaded();
      },
      onError: (Object error) {
        print("Loading messages failed: $error");
        emit(ChatFailure());
      },
    );
  }

  /// Adds the message to the local outbox immediately. Firestore persistence
  /// queues the same document offline; this method does not wait for network.
  Future<String?> sendTextMessage({
    required TextMessageEntity textMessageEntity,
    required String channelId,
  }) async {
    final id = textMessageEntity.messageId;
    if (id == null || id.isEmpty) return 'Missing message id';
    final queued = textMessageEntity.copyWith(pending: true);
    _outbox[id] = _GroupOutgoing(channelId, queued);
    _failedIds.remove(id);
    _emitLoaded();
    unawaited(_writeMessage(channelId, queued));
    return null;
  }

  Future<void> _writeMessage(String channelId, TextMessageEntity message) async {
    final id = message.messageId!;
    try {
      await sendTextMessageUseCase.call(message, channelId);
      _dispatchPushOnce(channelId, id);
      // The stream's metadata event confirms server acceptance and clears outbox.
    } catch (error) {
      print("Sending group message failed: $error");
      _failedIds.add(id);
      _emitLoaded();
    }
  }

  /// Retries the exact same document id so an uncertain earlier write cannot
  /// create a duplicate message.
  Future<String?> retryMessage(String messageId) async {
    final outgoing = _outbox[messageId];
    if (outgoing == null) return 'Message is no longer available to retry';
    _failedIds.remove(messageId);
    _emitLoaded();
    unawaited(_writeMessage(outgoing.channelId, outgoing.message));
    return null;
  }

  void _dispatchPushOnce(String channelId, String messageId) {
    if (!_pushRequestedIds.add(messageId)) return;
    unawaited(EgymtPushSender.dispatchMessage(
      channelType: 'group', channelId: channelId, messageId: messageId,
    ));
  }

  void _emitLoaded() {
    final channelId = _currentChannelId;
    if (isClosed || channelId == null) return;
    final merged = List<TextMessageEntity>.from(_serverMessages);
    final visibleIds = merged.map((m) => m.messageId).whereType<String>().toSet();
    for (final entry in _outbox.entries) {
      if (entry.value.channelId != channelId || visibleIds.contains(entry.key)) continue;
      merged.add(entry.value.message.copyWith(pending: !_failedIds.contains(entry.key)));
    }
    merged.sort((a, b) {
      final at = a.time?.millisecondsSinceEpoch ?? 0;
      final bt = b.time?.millisecondsSinceEpoch ?? 0;
      return at.compareTo(bt);
    });
    emit(ChatLoaded(
      messages: List<TextMessageEntity>.unmodifiable(merged),
      failedMessageIds: Set<String>.unmodifiable(_failedIds),
    ));
  }

  Future<String?> editMessage({
    required String channelId,
    required String messageId,
    required String content,
  }) async {
    try {
      await repository.editGroupMessage(channelId, messageId, content);
      return null;
    } catch (error) {
      return error.toString();
    }
  }

  Future<String?> deleteMessage({
    required String channelId,
    required String messageId,
  }) async {
    try {
      await repository.deleteGroupMessage(channelId, messageId);
      _outbox.remove(messageId);
      _failedIds.remove(messageId);
      return null;
    } catch (error) {
      return error.toString();
    }
  }

  @override
  Future<void> close() async {
    await _messagesSubscription?.cancel();
    return super.close();
  }
}
