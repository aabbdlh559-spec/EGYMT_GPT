import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:self_host_group_chat_app/features/data/locale/locale_logic.dart';

void main() {
  test('a saved supported language wins over the device language', () {
    final locale = LocaleLogic.resolve(savedCode: 'en', deviceLocale: Locale('ar'));
    expect(locale.languageCode, 'en');
  });

  test('an unsupported saved code falls back to the device language', () {
    final locale = LocaleLogic.resolve(savedCode: 'fr', deviceLocale: Locale('ar'));
    expect(locale.languageCode, 'ar');
  });

  test('first run on an Arabic device selects Arabic', () {
    final locale = LocaleLogic.resolve(savedCode: null, deviceLocale: Locale('ar', 'EG'));
    expect(locale.languageCode, 'ar');
  });

  test('first run on any other device selects English', () {
    final locale = LocaleLogic.resolve(savedCode: null, deviceLocale: Locale('de'));
    expect(locale.languageCode, 'en');
  });

  test('only Arabic is right-to-left', () {
    expect(LocaleLogic.isRtl(Locale('ar')), isTrue);
    expect(LocaleLogic.isRtl(Locale('en')), isFalse);
  });

  test('the account language wins over the device language when it is supported', () {
    expect(LocaleLogic.pickSaved(accountCode: 'ar', deviceCode: 'en'), 'ar');
  });

  test('the device language is kept when the account has none (new guest after sign-out)', () {
    expect(LocaleLogic.pickSaved(accountCode: null, deviceCode: 'ar'), 'ar');
    expect(LocaleLogic.pickSaved(accountCode: 'fr', deviceCode: 'ar'), 'ar');
  });

  test('nothing is picked when neither side has a supported language', () {
    expect(LocaleLogic.pickSaved(accountCode: null, deviceCode: null), isNull);
    expect(LocaleLogic.pickSaved(accountCode: 'fr', deviceCode: 'de'), isNull);
  });
}
