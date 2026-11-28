import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';

class TextMessageModel extends TextMessageEntity {
  TextMessageModel({
    String? recipientId,
    String? senderId,
    String? senderName,
    String? type,
    Timestamp? time,
    String? content,
    String? receiverName,
    String? messageId,
    String status = 'SENT',
    bool edited = false,
    bool pinned = false,
    ReplyPreview? replyTo,
    String? forwardedFrom,
    bool pending = false,
  }) : super(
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
          pending: pending,
        );

  /// Reads a message from either a group or a direct chat. Fields that older
  /// documents do not have fall back to their defaults.
  factory TextMessageModel.fromSnapshot(DocumentSnapshot snapshot) {
    final data = (snapshot.data() as Map<String, dynamic>?) ?? <String, dynamic>{};
    final time = data['time'];
    return TextMessageModel(
      recipientId: _optText(data, 'recipientId'),
      senderId: _optText(data, 'senderId'),
      senderName: _optText(data, 'senderName'),
      type: _optText(data, 'type'),
      time: time is Timestamp ? time : null,
      content: _optText(data, 'content'),
      receiverName: _optText(data, 'receiverName'),
      messageId: _optText(data, 'messageId'),
      status: _optText(data, 'status') ?? 'SENT',
      edited: data['edited'] == true,
      pinned: data['pinned'] == true,
      replyTo: _replyFrom(data['replyTo']),
      forwardedFrom: _optText(data, 'forwardedFrom'),
      pending: snapshot.metadata.hasPendingWrites,
    );
  }

  static String? _optText(Map<String, dynamic> data, String key) {
    final value = data[key];
    return value is String ? value : null;
  }

  static ReplyPreview? _replyFrom(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final id = _optText(map, 'messageId');
    if (id == null || id.isEmpty) return null;
    return ReplyPreview(
      messageId: id,
      senderName: _optText(map, 'senderName'),
      content: _optText(map, 'content'),
    );
  }

  /// Group chat document. Unchanged, so group chats keep working as before.
  Map<String, dynamic> toDocument() {
    return {
      "recipientId": recipientId,
      "senderId": senderId,
      "senderName": senderName,
      "type": type,
      "time": time,
      "content": content,
      "receiverName": receiverName,
      "messageId": messageId,
      "edited": edited,
      "pinned": pinned,
      "replyTo": replyTo == null
          ? null
          : {
              "messageId": replyTo!.messageId,
              "senderName": replyTo!.senderName,
              "content": replyTo!.content,
            },
    };
  }

  /// Direct chat document. Only the fields the security rules allow for create.
  Map<String, dynamic> toDirectDocument() {
    return {
      "messageId": messageId,
      "senderId": senderId,
      "senderName": senderName,
      "recipientId": recipientId,
      "receiverName": receiverName,
      "content": content,
      "type": type,
      "time": time,
      "status": "SENT",
      "edited": false,
      "pinned": false,
      "replyTo": replyTo == null
          ? null
          : {
              "messageId": replyTo!.messageId,
              "senderName": replyTo!.senderName,
              "content": replyTo!.content,
            },
      "forwardedFrom": forwardedFrom,
    };
  }
}
