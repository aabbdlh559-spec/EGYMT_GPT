import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/get_messages_usecase.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/send_text_message_usecase.dart';
import 'package:self_host_group_chat_app/features/domain/repositories/firebase_repository.dart';

part 'chat_state.dart';

class ChatCubit extends Cubit<ChatState> {
  final SendTextMessageUseCase sendTextMessageUseCase;
  final GetMessageUseCase getMessageUseCase;
  final FirebaseRepository repository;
  StreamSubscription<List<TextMessageEntity>>? _messagesSubscription;

  ChatCubit({required this.getMessageUseCase, required this.sendTextMessageUseCase, required this.repository})
      : super(ChatInitial());

  Future<void> getMessages({required String channelId}) async {
    emit(ChatLoading());
    await _messagesSubscription?.cancel();
    _messagesSubscription = getMessageUseCase.call(channelId).listen(
      (messages) => emit(ChatLoaded(messages: messages)),
      onError: (Object error) {
        print("Loading messages failed: $error");
        emit(ChatFailure());
      },
    );
  }

  Future<String?> sendTextMessage({
    required TextMessageEntity textMessageEntity,
    required String channelId,
  }) async {
    try {
      await sendTextMessageUseCase.call(textMessageEntity, channelId);
      return null;
    } catch (error) {
      return error.toString();
    }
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
