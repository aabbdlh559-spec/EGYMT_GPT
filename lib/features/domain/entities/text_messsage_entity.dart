import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

/// Snapshot of the message a reply points to. Stored with the reply, so the quote
/// still shows if the original is later edited or deleted.
class ReplyPreview extends Equatable {
  final String messageId;
  final String? senderName;
  final String? content;

  const ReplyPreview({required this.messageId, this.senderName, this.content});

  @override
  List<Object?> get props => [messageId, senderName, content];
}

class TextMessageEntity extends Equatable {
  final String? recipientId;
  final String? senderId;
  final String? senderName;
  final String? type;
  final Timestamp? time;
  final String? content;
  final String? receiverName;
  final String? messageId;

  /// Direct chats only: SENT, DELIVERED or READ. Group messages keep the default.
  final String status;
  final bool edited;
  final bool pinned;
  final ReplyPreview? replyTo;
  final String? forwardedFrom;

  /// True while the write is still waiting for the server (including offline).
  final bool pending;

  TextMessageEntity({
    this.recipientId,
    this.senderId,
    this.senderName,
    this.type,
    this.time,
    this.content,
    this.receiverName,
    this.messageId,
    this.status = 'SENT',
    this.edited = false,
    this.pinned = false,
    this.replyTo,
    this.forwardedFrom,
    this.pending = false,
  });

  TextMessageEntity copyWith({bool? pending}) {
    return TextMessageEntity(
      recipientId: recipientId,
      senderId: senderId,
      senderName: senderName,
      type: type,
      time: time,
      content: content,
      receiverName: receiverName,
      messageId: messageId,
      status: status,
      edited: edited,
      pinned: pinned,
      replyTo: replyTo,
      forwardedFrom: forwardedFrom,
      pending: pending ?? this.pending,
    );
  }

  // Nullable fields are compared as they are. Using `!` here crashed on null values.
  @override
  List<Object?> get props => [
        recipientId,
        senderId,
        senderName,
        type,
        time,
        content,
        receiverName,
        messageId,
        status,
        edited,
        pinned,
        replyTo,
        forwardedFrom,
        pending,
      ];
}
