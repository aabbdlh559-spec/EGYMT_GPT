import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/locale/language_store.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/locale/locale_cubit.dart';

LocaleCubit _cubit({
  required InMemoryLanguageStore device,
  required InMemoryAccountLanguageStore account,
  Locale deviceLocale = const Locale('en'),
}) {
  return LocaleCubit(
    deviceStore: device,
    accountStore: account,
    deviceLocale: () => deviceLocale,
  );
}

void main() {
  test('starts from the device language on first run', () {
    final cubit = _cubit(
      device: InMemoryLanguageStore(),
      account: InMemoryAccountLanguageStore(),
      deviceLocale: const Locale('ar'),
    );
    expect(cubit.state.languageCode, 'ar');
    cubit.close();
  });

  test('restore() applies the language saved on the device (app restart)', () async {
    final device = InMemoryLanguageStore(value: 'ar');
    final cubit = _cubit(device: device, account: InMemoryAccountLanguageStore());
    expect(cubit.state.languageCode, 'en');
    await cubit.restore();
    expect(cubit.state.languageCode, 'ar');
    await cubit.close();
  });

  test('restore() ignores an unsupported saved value', () async {
    final cubit = _cubit(
      device: InMemoryLanguageStore(value: 'fr'),
      account: InMemoryAccountLanguageStore(),
    );
    await cubit.restore();
    expect(cubit.state.languageCode, 'en');
    await cubit.close();
  });

  test('setLanguage saves on the device and the account', () async {
    final device = InMemoryLanguageStore();
    final account = InMemoryAccountLanguageStore();
    final cubit = _cubit(device: device, account: account);

    final result = await cubit.setLanguage('u1', 'ar');

    expect(result, LanguageSaveResult.synced);
    expect(cubit.state.languageCode, 'ar');
    expect(device.value, 'ar');
    expect(account.values['u1'], 'ar');
    await cubit.close();
  });

  test('setLanguage rejects an unsupported code and changes nothing', () async {
    final device = InMemoryLanguageStore();
    final cubit = _cubit(device: device, account: InMemoryAccountLanguageStore());
    expect(await cubit.setLanguage('u1', 'fr'), LanguageSaveResult.invalid);
    expect(cubit.state.languageCode, 'en');
    expect(device.value, isNull);
    await cubit.close();
  });

  test('the language stays applied and is reported when the account write fails', () async {
    final device = InMemoryLanguageStore();
    final cubit = _cubit(device: device, account: InMemoryAccountLanguageStore(fail: true));
    expect(await cubit.setLanguage('u1', 'ar'), LanguageSaveResult.deviceOnly);
    expect(cubit.state.languageCode, 'ar');
    expect(device.value, 'ar');
    await cubit.close();
  });

  test('notSaved is reported when nothing could be written', () async {
    final cubit = _cubit(
      device: InMemoryLanguageStore(failWrites: true),
      account: InMemoryAccountLanguageStore(fail: true),
    );
    expect(await cubit.setLanguage('u1', 'ar'), LanguageSaveResult.notSaved);
    expect(cubit.state.languageCode, 'ar');
    await cubit.close();
  });

  test('sign-out then a new guest: the device language survives and is copied to the new account',
      () async {
    final device = InMemoryLanguageStore();
    final account = InMemoryAccountLanguageStore();
    final cubit = _cubit(device: device, account: account);

    await cubit.setLanguage('guest-1', 'ar');
    // Sign out. The cubit is not touched. A brand new guest signs in:
    await cubit.loadForUser('guest-2');

    expect(cubit.state.languageCode, 'ar');
    expect(account.values['guest-2'], 'ar');
    await cubit.close();
  });

  test('a language stored on the account wins and is copied to the device', () async {
    final device = InMemoryLanguageStore(value: 'en');
    final account = InMemoryAccountLanguageStore()..values['u1'] = 'ar';
    final cubit = _cubit(device: device, account: account);

    await cubit.loadForUser('u1');

    expect(cubit.state.languageCode, 'ar');
    expect(device.value, 'ar');
    await cubit.close();
  });

  test('offline sign-in keeps the device language', () async {
    final device = InMemoryLanguageStore(value: 'ar');
    final cubit = _cubit(device: device, account: InMemoryAccountLanguageStore(fail: true));
    await cubit.loadForUser('u1');
    expect(cubit.state.languageCode, 'ar');
    await cubit.close();
  });

  test('setDeviceLanguage (access screen) saves on the device only', () async {
    final device = InMemoryLanguageStore();
    final account = InMemoryAccountLanguageStore();
    final cubit = _cubit(device: device, account: account);
    await cubit.setDeviceLanguage('ar');
    expect(cubit.state.languageCode, 'ar');
    expect(device.value, 'ar');
    expect(account.values, isEmpty);
    await cubit.close();
  });
}
