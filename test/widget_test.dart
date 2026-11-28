import 'package:flutter_test/flutter_test.dart';

import 'package:self_host_group_chat_app/app_const.dart';

// The previous default counter test referenced a widget that does not exist in
// this app and would always fail. Replaced with a basic sanity check that does
// not require a Firebase connection.
void main() {
  test('App name is EGYMT', () {
    expect(AppConst.appName, 'EGYMT');
  });
}
