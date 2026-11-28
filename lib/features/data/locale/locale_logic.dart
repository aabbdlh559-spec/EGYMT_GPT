import 'dart:ui';

/// Pure locale rules. No Flutter widgets or Firebase types, so they can be tested directly.
class LocaleLogic {
  static const List<String> supportedCodes = ['en', 'ar'];

  static bool isSupported(String? code) => code != null && supportedCodes.contains(code);

  /// The saved choice wins when it is supported. Otherwise the device language decides:
  /// Arabic devices get Arabic, everything else gets English.
  static Locale resolve({String? savedCode, required Locale deviceLocale}) {
    if (isSupported(savedCode)) return Locale(savedCode!);
    return Locale(deviceLocale.languageCode == 'ar' ? 'ar' : 'en');
  }

  /// Chooses between the language stored on the account and the one stored on this device.
  /// The account wins when it has a supported value (so a user sees the same language on
  /// every device). Otherwise the device value is kept, which is what makes the choice
  /// survive a sign-out that creates a brand new guest account.
  static String? pickSaved({String? accountCode, String? deviceCode}) {
    if (isSupported(accountCode)) return accountCode;
    if (isSupported(deviceCode)) return deviceCode;
    return null;
  }

  static bool isRtl(Locale locale) => locale.languageCode == 'ar';
}
