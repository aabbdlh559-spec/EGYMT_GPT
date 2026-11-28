import 'dart:ui';

import 'package:bloc/bloc.dart';
import 'package:self_host_group_chat_app/features/data/locale/language_store.dart';
import 'package:self_host_group_chat_app/features/data/locale/locale_logic.dart';

/// Result of saving a language choice.
enum LanguageSaveResult {
  /// Unsupported code. Nothing changed.
  invalid,

  /// Saved on this device and on the account.
  synced,

  /// Saved on this device only (account write failed, for example offline).
  deviceOnly,

  /// Applied for this run, but could not be saved anywhere.
  notSaved,
}

/// Holds the app language.
///
/// Persistence:
///  - on this device (shared_preferences): survives restarts and sign-out;
///  - on the account (`users/{uid}.language`): follows the user to other devices.
class LocaleCubit extends Cubit<Locale> {
  final LanguageStore _deviceStore;
  final AccountLanguageStore _accountStore;
  final Locale Function() _deviceLocale;

  LocaleCubit({
    LanguageStore? deviceStore,
    AccountLanguageStore? accountStore,
    Locale Function()? deviceLocale,
  })  : _deviceStore = deviceStore ?? const SharedPrefsLanguageStore(),
        _accountStore = accountStore ?? const FirestoreAccountLanguageStore(),
        _deviceLocale = deviceLocale ?? (() => PlatformDispatcher.instance.locale),
        super(LocaleLogic.resolve(
          deviceLocale: (deviceLocale ?? (() => PlatformDispatcher.instance.locale))(),
        ));

  /// Reads the language saved on this device. Call before the first frame.
  Future<void> restore() async {
    try {
      final saved = await _deviceStore.read();
      if (isClosed) return;
      emit(LocaleLogic.resolve(savedCode: saved, deviceLocale: _deviceLocale()));
    } catch (error) {
      print('Restoring saved language failed: $error');
    }
  }

  /// Called once a user is signed in (including a new guest after sign-out).
  /// An account value wins and is copied to the device. Without one, the device
  /// choice is kept and copied to the account (best effort).
  Future<void> loadForUser(String uid) async {
    String? accountCode;
    try {
      accountCode = await _accountStore.read(uid);
    } catch (error) {
      print('Loading account language failed: $error');
    }
    String? deviceCode;
    try {
      deviceCode = await _deviceStore.read();
    } catch (_) {}

    final chosen = LocaleLogic.pickSaved(accountCode: accountCode, deviceCode: deviceCode);
    if (isClosed) return;
    emit(LocaleLogic.resolve(savedCode: chosen, deviceLocale: _deviceLocale()));

    if (chosen == null) return;
    if (chosen != deviceCode) {
      try {
        await _deviceStore.write(chosen);
      } catch (_) {}
    }
    if (chosen != accountCode) {
      try {
        await _accountStore.write(uid, chosen);
      } catch (error) {
        print('Copying language to the account failed: $error');
      }
    }
  }

  /// Switches the language when nobody is signed in (the access screen).
  /// Saved on this device only; it is copied to the account after sign-in.
  Future<void> setDeviceLanguage(String code) async {
    if (!LocaleLogic.isSupported(code)) return;
    emit(Locale(code));
    try {
      await _deviceStore.write(code);
    } catch (error) {
      print('Saving language on the device failed: $error');
    }
  }

  /// Switches the language now and saves it.
  Future<LanguageSaveResult> setLanguage(String uid, String code) async {
    if (!LocaleLogic.isSupported(code)) return LanguageSaveResult.invalid;
    emit(Locale(code));

    var deviceSaved = true;
    try {
      await _deviceStore.write(code);
    } catch (error) {
      deviceSaved = false;
      print('Saving language on the device failed: $error');
    }

    var accountSaved = true;
    try {
      await _accountStore.write(uid, code);
    } catch (error) {
      accountSaved = false;
      print('Saving language on the account failed: $error');
    }

    if (deviceSaved && accountSaved) return LanguageSaveResult.synced;
    if (deviceSaved || accountSaved) return LanguageSaveResult.deviceOnly;
    return LanguageSaveResult.notSaved;
  }
}
