import 'package:flutter_test/flutter_test.dart';

import 'package:self_host_group_chat_app/features/data/direct_chat/direct_chat_service.dart';

void main() {
  test('chat id is the same for both users regardless of order', () {
    expect(
      DirectChatService.chatIdFor('uidB', 'uidA'),
      DirectChatService.chatIdFor('uidA', 'uidB'),
    );
  });

  test('chat id is sorted and joined with an underscore', () {
    expect(DirectChatService.chatIdFor('uidB', 'uidA'), 'uidA_uidB');
  });

  test('a user cannot chat with themselves', () {
    expect(() => DirectChatService.chatIdFor('same', 'same'), throwsArgumentError);
  });

  test('empty ids are rejected', () {
    expect(() => DirectChatService.chatIdFor('', 'uidA'), throwsArgumentError);
    expect(() => DirectChatService.chatIdFor('uidA', ''), throwsArgumentError);
  });
}
