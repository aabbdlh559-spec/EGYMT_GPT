import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/profile_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a user ID always maps to the same valid local avatar', () {
    final first = avatarIndexForUserId('user-123');
    expect(first, isNotNull);
    expect(first, inInclusiveRange(1, 12));
    expect(avatarIndexForUserId('user-123'), first);
  });

  test('empty user IDs do not invent an avatar identity', () {
    expect(avatarIndexForUserId(null), isNull);
    expect(avatarIndexForUserId('   '), isNull);
  });

  test('all twelve anime avatars are bundled Flutter assets', () async {
    for (var index = 1; index <= 12; index++) {
      final number = index.toString().padLeft(2, '0');
      await rootBundle.load('assets/avatars/avatar_$number.png');
    }
  });
}
