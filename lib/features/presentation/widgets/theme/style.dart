import 'package:flutter/material.dart';

// ===== EGYMT identity: black and orange =====
const Color egBlack = Color(0xFF0A0A0A); // deep background
const Color egCharcoal = Color(0xFF151515); // cards and sheets
const Color egSurface = Color(0xFF1E1E1E); // inputs and raised surfaces
const Color egBorder = Color(0xFF2A2A2A); // borders and dividers
const Color egOrange = Color(0xFFFF6A13); // primary actions
const Color egOrangeSoft = Color(0xFFFFA25E); // interaction and selection
const Color egText = Color(0xFFEDEDED); // primary text
const Color egMuted = Color(0xFF8A8A8A); // secondary text
const Color egError = Color(0xFFE5484D);
const Color egOnline = Color(0xFF3DD68C); // online presence

// ===== Legacy names kept so existing imports still compile. They now map to the EGYMT palette. =====
const Color darkPrimaryColor = egOrange;
const Color lightPrimaryColor = egOrangeSoft;
const Color primaryColor = egOrange;
const Color colorD96F43 = egOrange;
const Color textIconColor = egText;
const Color textPrimaryColor = egText;
const Color dividerColor = egBorder;
const Color textIconColorGray = egMuted;
const Color greenColor = egOrange;
const Color color747480 = egMuted;
const Color colorC1C1C1 = Color(0xFF5A5A5A);

ThemeData buildEgymtTheme() {
  final base = ThemeData.dark();
  return base.copyWith(
    scaffoldBackgroundColor: egBlack,
    canvasColor: egBlack,
    cardColor: egCharcoal,
    dividerColor: egBorder,
    primaryColor: egOrange,
    colorScheme: base.colorScheme.copyWith(
      primary: egOrange,
      secondary: egOrangeSoft,
      surface: egCharcoal,
      error: egError,
      onPrimary: Colors.black,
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
      backgroundColor: egOrange,
      foregroundColor: Colors.black,
    ),
    // No bundled font family is requested. Cairo files are not in the project yet,
    // so the platform font is used and Arabic glyphs come from the system fallback.
    textTheme: base.textTheme.apply(
      bodyColor: egText,
      displayColor: egText,
    ),
  );
}
