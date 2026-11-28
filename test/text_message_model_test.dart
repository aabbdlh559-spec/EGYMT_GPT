import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/text_message_model.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';

void main() {
  group('group message serialization', () {
    test('preserves reply preview fields', () {
      final model = TextMessageModel(
        messageId: 'message-1',
        senderId: 'user-1',
        senderName: 'Sender',
        content: 'A reply',
        type: 'TEXT',
        time: Timestamp.fromDate(DateTime(2026, 11, 23)),
        replyTo: const ReplyPreview(
          messageId: 'original-1',
          senderName: 'Original sender',
          content: 'Original text',
        ),
      );

      final data = model.toDocument();
      expect(data['messageId'], 'message-1');
      expect(data['replyTo'], {
        'messageId': 'original-1',
        'senderName': 'Original sender',
        'content': 'Original text',
      });
    });

    test('keeps replyTo null when a message is not a reply', () {
      final data = TextMessageModel(
        messageId: 'message-2',
        content: 'Normal message',
        type: 'TEXT',
      ).toDocument();

      expect(data['replyTo'], isNull);
    });
  });

  group('direct message serialization', () {
    test('writes only the supported text-message schema', () {
      final model = TextMessageModel(
        messageId: 'direct-1',
        senderId: 'user-a',
        senderName: 'Alice',
        recipientId: 'user-b',
        receiverName: 'Bob',
        content: 'Hello',
        type: 'TEXT',
        time: Timestamp.fromDate(DateTime(2026, 11, 23)),
        replyTo: const ReplyPreview(
          messageId: 'previous-1',
          senderName: 'Bob',
          content: 'Hi',
        ),
        forwardedFrom: 'source-chat',
      );

      final data = model.toDirectDocument();

      expect(data.keys.toSet(), {
        'messageId',
        'senderId',
        'senderName',
        'recipientId',
        'receiverName',
        'content',
        'type',
        'time',
        'status',
        'edited',
        'pinned',
        'replyTo',
        'forwardedFrom',
      });
      expect(data['status'], 'SENT');
      expect(data['edited'], isFalse);
      expect(data['pinned'], isFalse);
      expect(data['replyTo'], {
        'messageId': 'previous-1',
        'senderName': 'Bob',
        'content': 'Hi',
      });
      expect(data['forwardedFrom'], 'source-chat');
    });
  });
}
