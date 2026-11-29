import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/text_message_model.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';

/// Private one-to-one chats, stored in the top-level collection `directChats`.
///
/// The chat id is the two UIDs sorted and joined with '_'. Both users compute the
/// same id, so no lookup is needed and the same pair never gets two chats.
/// Nothing is written into another user's documents, and no group path is used.
class DirectChatService {
  static const String collection = 'directChats';

  /// How long a send waits for the server before the caller is told it is stuck.
  /// The write itself stays queued by Firestore and is not cancelled.
  static const Duration sendTimeout = Duration(seconds: 20);

  /// Typing is considered stale after this long without a refresh.
  static const Duration typingTtl = Duration(seconds: 8);

  final FirebaseFirestore _firestore;

  DirectChatService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  /// Deterministic id for a pair of users. Throws for an empty id or for a
  /// user trying to chat with themselves.
  static String chatIdFor(String a, String b) {
    if (a.isEmpty || b.isEmpty) {
      throw ArgumentError('User ids must not be empty');
    }
    if (a == b) {
      throw ArgumentError('A user cannot start a chat with themselves');
    }
    final sorted = [a, b]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }

  /// Creates the chat document if it does not exist. Safe to call repeatedly.
  Future<String> openChat({
    required String myUid,
    required String otherUid,
  }) async {
    final chatId = chatIdFor(myUid, otherUid);
    final members = [myUid, otherUid]..sort();
    await _chatRef(chatId).set({'members': members}, SetOptions(merge: true));
    return chatId;
  }

  /// Generates a message id without writing anything. Retries reuse this id,
  /// so a message that is sent twice is still stored once.
  String newMessageId(String chatId) {
    return _chatRef(chatId).collection('messages').doc().id;
  }

  /// Writes a message and refreshes the chat preview in one batch.
  /// Writing the same [messageId] again replaces the same document, so a retry
  /// cannot create a duplicate.
  Future<void> sendText({
    required String chatId,
    required String messageId,
    required String senderId,
    required String senderName,
    required String content,
    required Timestamp time,
    ReplyPreview? replyTo,
    String? forwardedFrom,
  }) async {
    final text = content.trim();
    if (text.isEmpty) {
      throw ArgumentError('Message is empty');
    }
    final chatRef = _chatRef(chatId);
    final messageRef = chatRef.collection('messages').doc(messageId);
    final message = TextMessageModel(
      messageId: messageId,
      senderId: senderId,
      senderName: senderName,
      content: text,
      type: 'TEXT',
      time: time,
      replyTo: replyTo,
      forwardedFrom: forwardedFrom,
    ).toDirectDocument();

    final batch = _firestore.batch();
    batch.set(messageRef, message);
    batch.update(chatRef, {
      'lastMessage': text,
      'lastTime': time,
      'lastSenderId': senderId,
    });
    await batch.commit().timeout(sendTimeout);
  }

  /// Sends an uploaded image or voice note as a media message.
  /// The URL is stored in the existing content field to keep old TEXT documents
  /// and message parsing backwards-compatible.
  Future<void> sendMedia({
    required String chatId,
    required String messageId,
    required String senderId,
    required String senderName,
    required String content,
    required String type,
    required String previewText,
    required Timestamp time,
  }) async {
    if (content.trim().isEmpty || previewText.trim().isEmpty || !['IMAGE', 'AUDIO'].contains(type)) {
      throw ArgumentError('Invalid media message');
    }
    final chatRef = _chatRef(chatId);
    final messageRef = chatRef.collection('messages').doc(messageId);
    final message = TextMessageModel(
      messageId: messageId,
      senderId: senderId,
      senderName: senderName,
      content: content.trim(),
      type: type,
      time: time,
    ).toDirectDocument();

    final batch = _firestore.batch();
    batch.set(messageRef, message);
    batch.update(chatRef, {
      'lastMessage': previewText.trim(),
      'lastTime': time,
      'lastSenderId': senderId,
    });
    await batch.commit().timeout(sendTimeout);
  }

  /// Edits the text of a message. The rules allow this only for the sender.
  Future<void> editMessage({
    required String chatId,
    required String messageId,
    required String newContent,
  }) {
    return _messageRef(chatId, messageId).update({
      'content': newContent.trim(),
      'edited': true,
      'editedAt': Timestamp.now(),
    });
  }

  /// Deletes a message. The rules allow this only for the sender.
  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) {
    return _messageRef(chatId, messageId).delete();
  }

  /// Pins or unpins any message in the chat. Either participant may do this.
  Future<void> setPinned({
    required String chatId,
    required String messageId,
    required bool pinned,
    required String byUid,
  }) {
    return _messageRef(chatId, messageId).update({
      'pinned': pinned,
      'pinnedBy': pinned ? byUid : null,
      'pinnedAt': pinned ? Timestamp.now() : null,
    });
  }

  /// Moves a message status forward. Called by the recipient only.
  Future<void> markStatus({
    required String chatId,
    required String messageId,
    required String status,
  }) {
    return _messageRef(chatId, messageId).update({'status': status});
  }

  /// Sets this user's typing flag. Each user writes only their own document.
  Future<void> setTyping({
    required String chatId,
    required String uid,
    required bool isTyping,
  }) {
    return _chatRef(chatId).collection('typing').doc(uid).set({
      'isTyping': isTyping,
      'updatedAt': Timestamp.now(),
    });
  }

  /// True while the other user is typing and their flag was refreshed recently.
  ///
  /// Firestore snapshots alone do not emit when a timestamp simply becomes old.
  /// Recheck the last snapshot periodically so a typing indicator also expires
  /// when the other device closes unexpectedly and sends no final "false" write.
  Stream<bool> typingStream({required String chatId, required String otherUid}) {
    final controller = StreamController<bool>();
    final typingRef = _chatRef(chatId).collection('typing').doc(otherUid);
    DocumentSnapshot<Map<String, dynamic>>? latest;

    bool isCurrentlyTyping() {
      final data = latest?.data();
      if (data == null) return false;
      final updatedAt = data['updatedAt'];
      if (data['isTyping'] != true || updatedAt is! Timestamp) return false;
      final age = DateTime.now().difference(updatedAt.toDate());
      return !age.isNegative && age < typingTtl;
    }

    final subscription = typingRef.snapshots().listen(
      (snapshot) {
        latest = snapshot;
        if (!controller.isClosed) controller.add(isCurrentlyTyping());
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      },
    );
    final expiryTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!controller.isClosed) controller.add(isCurrentlyTyping());
    });

    controller.onCancel = () async {
      expiryTimer.cancel();
      await subscription.cancel();
    };
    return controller.stream.distinct();
  }

  /// Live messages for a chat, oldest first. Includes local pending writes, so
  /// messages sent offline appear immediately and are marked as pending.
  Stream<List<TextMessageEntity>> messages(String chatId) {
    return _chatRef(chatId)
        .collection('messages')
        .orderBy('time')
        .snapshots(includeMetadataChanges: true)
        .map<List<TextMessageEntity>>((snapshot) => snapshot.docs
            .map<TextMessageEntity>((doc) => TextMessageModel.fromSnapshot(doc))
            .toList());
  }

  DocumentReference<Map<String, dynamic>> _chatRef(String chatId) {
    return _firestore.collection(collection).doc(chatId);
  }

  DocumentReference<Map<String, dynamic>> _messageRef(String chatId, String messageId) {
    return _chatRef(chatId).collection('messages').doc(messageId);
  }
}
