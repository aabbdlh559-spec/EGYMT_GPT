import 'package:flutter_test/flutter_test.dart';

import 'package:self_host_group_chat_app/features/data/direct_chat/message_rules.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';

TextMessageEntity msg({
  String id = 'm1',
  String sender = 'alice',
  String content = 'Hello there',
  String status = 'SENT',
  bool pending = false,
  String type = 'TEXT',
}) {
  return TextMessageEntity(
    messageId: id,
    senderId: sender,
    content: content,
    type: type,
    status: status,
    pending: pending,
  );
}

void main() {
  group('edit and delete ownership', () {
    test('sender can edit and delete own text message', () {
      expect(MessageRules.canEditOrDelete(msg(sender: 'alice'), 'alice'), isTrue);
    });

    test('other user cannot edit or delete the message', () {
      expect(MessageRules.canEditOrDelete(msg(sender: 'alice'), 'bob'), isFalse);
    });

    test('non-text messages cannot be edited or deleted here', () {
      expect(MessageRules.canEditOrDelete(msg(sender: 'alice', type: 'IMAGE'), 'alice'), isFalse);
    });
  });

  group('status moves forward only', () {
    test('SENT to DELIVERED and READ are allowed', () {
      expect(MessageRules.isForwardStatus('SENT', 'DELIVERED'), isTrue);
      expect(MessageRules.isForwardStatus('SENT', 'READ'), isTrue);
    });

    test('DELIVERED to READ is allowed', () {
      expect(MessageRules.isForwardStatus('DELIVERED', 'READ'), isTrue);
    });

    test('moving backwards or to the same status is rejected', () {
      expect(MessageRules.isForwardStatus('READ', 'DELIVERED'), isFalse);
      expect(MessageRules.isForwardStatus('READ', 'READ'), isFalse);
      expect(MessageRules.isForwardStatus('DELIVERED', 'SENT'), isFalse);
    });

    test('unknown statuses are rejected', () {
      expect(MessageRules.isForwardStatus('SENT', 'SEEN'), isFalse);
    });
  });

  group('acknowledgements', () {
    test('incoming SENT message needs a delivery ack', () {
      expect(MessageRules.needsDeliveryAck(msg(sender: 'bob', status: 'SENT'), 'alice'), isTrue);
    });

    test('own message never needs an ack', () {
      expect(MessageRules.needsDeliveryAck(msg(sender: 'alice'), 'alice'), isFalse);
      expect(MessageRules.needsReadAck(msg(sender: 'alice', status: 'DELIVERED'), 'alice'), isFalse);
    });

    test('pending incoming message is not acknowledged yet', () {
      expect(MessageRules.needsDeliveryAck(msg(sender: 'bob', pending: true), 'alice'), isFalse);
    });

    test('read ack applies to SENT or DELIVERED incoming messages only', () {
      expect(MessageRules.needsReadAck(msg(sender: 'bob', status: 'DELIVERED'), 'alice'), isTrue);
      expect(MessageRules.needsReadAck(msg(sender: 'bob', status: 'READ'), 'alice'), isFalse);
    });
  });

  group('search', () {
    final list = [
      msg(id: '1', content: 'Meeting at Noon'),
      msg(id: '2', content: 'bring the keys'),
      msg(id: '3', content: 'no match here'),
    ];

    test('is case-insensitive', () {
      expect(MessageRules.search(list, 'MEETING').map((m) => m.messageId), ['1']);
    });

    test('empty or blank query returns nothing', () {
      expect(MessageRules.search(list, ''), isEmpty);
      expect(MessageRules.search(list, '   '), isEmpty);
    });

    test('returns every matching message', () {
      expect(MessageRules.search(list, 'e').map((m) => m.messageId), ['1', '2', '3']);
    });
  });

  group('delivery acknowledgement edge cases', () {
    test('READ messages are not acknowledged again', () {
      expect(MessageRules.needsReadAck(msg(sender: 'bob', status: 'READ'), 'alice'), isFalse);
    });

    test('pending messages are not acknowledged before server confirmation', () {
      expect(MessageRules.needsDeliveryAck(msg(sender: 'bob', pending: true), 'alice'), isFalse);
      expect(MessageRules.needsReadAck(msg(sender: 'bob', pending: true), 'alice'), isFalse);
    });

    test('invalid status values cannot move forward', () {
      expect(MessageRules.isForwardStatus('UNKNOWN', 'READ'), isFalse);
      expect(MessageRules.isForwardStatus('SENT', 'UNKNOWN'), isFalse);
    });
  });

  test('entity equality does not crash on null fields', () {
    final a = TextMessageEntity(content: 'x');
    final b = TextMessageEntity(content: 'x');
    expect(a == b, isTrue);
  });
  group('block rules', () {
    test('private chat is blocked when either side blocks', () {
      expect(MessageRules.blockedEitherWay(blockedByMe: true, blockedByOther: false), isTrue);
      expect(MessageRules.blockedEitherWay(blockedByMe: false, blockedByOther: true), isTrue);
      expect(MessageRules.blockedEitherWay(blockedByMe: true, blockedByOther: true), isTrue);
    });

    test('private chat is allowed only when neither side blocks', () {
      expect(MessageRules.blockedEitherWay(blockedByMe: false, blockedByOther: false), isFalse);
    });
  });

}

