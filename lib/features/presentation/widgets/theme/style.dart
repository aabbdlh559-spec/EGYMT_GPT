import 'package:flutter/material.dart';

// EGYMT selectable color palettes. The selected palette is updated by ThemeCubit
// and restored from SharedPreferences before the app's first frame.
enum EgymtThemeChoice { orange, monochrome, blue, pink }

class EgymtPalette {
  static EgymtThemeChoice current = EgymtThemeChoice.orange;

  static Color get background => const Color(0xFF080808);
  static Color get card => current == EgymtThemeChoice.monochrome
      ? const Color(0xFF171717)
      : const Color(0xFF151515);
  static Color get surface => current == EgymtThemeChoice.monochrome
      ? const Color(0xFF242424)
      : const Color(0xFF1E1E1E);
  static Color get border => current == EgymtThemeChoice.monochrome
      ? const Color(0xFF3A3A3A)
      : const Color(0xFF2A2A2A);
  static Color get primary {
    switch (current) {
      case EgymtThemeChoice.monochrome:
        return const Color(0xFFF4F4F4);
      case EgymtThemeChoice.blue:
        return const Color(0xFF258BFF);
      case EgymtThemeChoice.orange:
        return const Color(0xFFFF6A13);
      case EgymtThemeChoice.pink:
        return const Color(0xFFFF4F9A);
    }
  }
  static Color get primarySoft {
    switch (current) {
      case EgymtThemeChoice.monochrome:
        return const Color(0xFFBDBDBD);
      case EgymtThemeChoice.blue:
        return const Color(0xFF79B8FF);
      case EgymtThemeChoice.orange:
        return const Color(0xFFFFA25E);
      case EgymtThemeChoice.pink:
        return const Color(0xFFFF9FC5);
    }
  }
  static Color get text => const Color(0xFFEDEDED);
  static Color get muted => const Color(0xFF8A8A8A);
  static Color get error => const Color(0xFFE5484D);
  static Color get online => const Color(0xFF3DD68C);
}

// Dynamic color names keep existing widgets connected to the selected palette.
Color get egBlack => EgymtPalette.background;
Color get egCharcoal => EgymtPalette.card;
Color get egSurface => EgymtPalette.surface;
Color get egBorder => EgymtPalette.border;
Color get egOrange => EgymtPalette.primary;
Color get egOrangeSoft => EgymtPalette.primarySoft;
Color get egText => EgymtPalette.text;
Color get egMuted => EgymtPalette.muted;
Color get egError => EgymtPalette.error;
Color get egOnline => EgymtPalette.online;

// Legacy names kept for compatibility with older widgets.
Color get darkPrimaryColor => egOrange;
Color get lightPrimaryColor => egOrangeSoft;
Color get primaryColor => egOrange;
Color get colorD96F43 => egOrange;
Color get textIconColor => egText;
Color get textPrimaryColor => egText;
Color get dividerColor => egBorder;
Color get textIconColorGray => egMuted;
Color get greenColor => egOrange;
Color get color747480 => egMuted;
const Color colorC1C1C1 = Color(0xFF5A5A5A);

ThemeData buildEgymtTheme() {
  final base = ThemeData.dark();
  final primary = egOrange;
  return base.copyWith(
    scaffoldBackgroundColor: egBlack,
    canvasColor: egBlack,
    cardColor: egCharcoal,
    dividerColor: egBorder,
    primaryColor: primary,
    colorScheme: base.colorScheme.copyWith(
      primary: primary,
      secondary: egOrangeSoft,
      surface: egCharcoal,
      error: egError,
      onPrimary: EgymtPalette.current == EgymtThemeChoice.monochrome
          ? Colors.black
          : Colors.white,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: egBlack,
      elevation: 0,
      iconTheme: IconThemeData(color: egText),
      titleTextStyle: TextStyle(
        color: egText,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: EgymtPalette.current == EgymtThemeChoice.monochrome
          ? Colors.black
          : Colors.white,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: egText,
      displayColor: egText,
    ),
  );
}
