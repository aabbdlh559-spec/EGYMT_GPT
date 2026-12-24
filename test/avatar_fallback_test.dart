import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all twelve anime avatars are bundled Flutter assets', () async {
    for (var index = 1; index <= 12; index++) {
      final number = index.toString().padLeft(2, '0');
      await rootBundle.load('assets/avatars/avatar_$number.png');
    }
  });
}
