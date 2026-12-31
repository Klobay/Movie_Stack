import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class C {
  static const bg = Color(0xFF0E0C0D);
  static const card = Color(0xFF1A1617);
  static const sheet = Color(0xFF1C1819);
  static const line = Color(0xFF392F31);
  static const ink = Color(0xFFF7F2EA);
  static const ink2 = Color(0xFFDDD3C7);
  static const muted = Color(0xFF9A8F89);
  static const gold = Color(0xFFF4B942);
  static const goldSoft = Color(0xFFF7C873);
  static const goldDeep = Color(0xFF3B2A12);
  static const onGold = Color(0xFF1E1507);
  static const crimson = Color(0xFFC0304A);
  static const danger = Color(0xFFF08080);
  static const dangerLine = Color(0xFF9E4C4C);
}

TextStyle ts(double size, {Color color = C.ink, FontWeight w = FontWeight.w400, double? ls, double? h}) =>
    TextStyle(fontFamily: 'Inter', fontSize: size, color: color, fontWeight: w, letterSpacing: ls, height: h);

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Inter',
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Colors.transparent,
    colorScheme: const ColorScheme.dark(primary: C.gold, onPrimary: C.onGold, secondary: C.gold, surface: C.bg, error: C.danger),
  );
  return base.copyWith(
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textSelectionTheme: const TextSelectionThemeData(cursorColor: C.gold, selectionColor: Color(0x55F4B942), selectionHandleColor: C.gold),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.gold, linearTrackColor: C.line),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: C.card,
      contentTextStyle: ts(14),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: C.line)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: C.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: ts(18, w: FontWeight.w600),
      contentTextStyle: ts(14, color: C.muted, h: 1.5),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.gold, textStyle: ts(14, w: FontWeight.w600))),
  );
}

const overlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarContrastEnforced: false,
  systemNavigationBarIconBrightness: Brightness.light,
  systemNavigationBarDividerColor: Colors.transparent,
);
