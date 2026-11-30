import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';

/// Pure rules for direct chat messages. No Firebase types, so they can be tested directly.
class MessageRules {
  static const List<String> statusOrder = ['SENT', 'DELIVERED', 'READ'];

  /// A private chat is blocked if either participant has blocked the other.
  static bool blockedEitherWay({required bool blockedByMe, required bool blockedByOther}) =>
      blockedByMe || blockedByOther;

  /// Only the sender may edit or delete a message, and only text messages.
  static bool canEditOrDelete(TextMessageEntity message, String myUid) {
    return message.senderId == myUid && message.type == 'TEXT';
  }

  /// Status only moves forward: SENT -> DELIVERED -> READ.
  static bool isForwardStatus(String from, String to) {
    final fromIndex = statusOrder.indexOf(from);
    final toIndex = statusOrder.indexOf(to);
    return fromIndex >= 0 && toIndex > fromIndex;
  }

  /// Messages from the other person that this device has not yet acknowledged.
  static bool needsDeliveryAck(TextMessageEntity message, String myUid) {
    return message.senderId != myUid && !message.pending && message.status == 'SENT';
  }

  static bool needsReadAck(TextMessageEntity message, String myUid) {
    return message.senderId != myUid &&
        !message.pending &&
        (message.status == 'SENT' || message.status == 'DELIVERED');
  }

  /// Case-insensitive search over loaded text. An empty query returns nothing.
  static List<TextMessageEntity> search(List<TextMessageEntity> messages, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return <TextMessageEntity>[];
    return messages
        .where((m) => (m.content ?? '').toLowerCase().contains(q))
        .toList();
  }
}
