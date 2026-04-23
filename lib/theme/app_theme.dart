import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// Light palette
const _lightBg = Color(0xFFFFFFFF);
const _lightText = Color(0xFF1C1C1E);
const _lightMuted = Color(0xFF8E8E93);
const _lightVerseNum = Color(0xFFC7C7CC);
const _lightDivider = Color(0xFFF2F2F7);
const _lightHighlight = Color(0xFFEEF0F5);
const _lightBorder = Color(0xFFE5E5EA);

// Dark palette
const _darkBg = Color(0xFF0E0E10);
const _darkSurface = Color(0xFF1C1C1E);
const _darkText = Color(0xFFECECF0);
const _darkMuted = Color(0xFF8E8E93);
const _darkVerseNum = Color(0xFF48484A);
const _darkDivider = Color(0xFF2C2C2E);
const _darkHighlight = Color(0xFF2C2C3A);
const _darkBorder = Color(0xFF2C2C2E);

class AppColors {
  final Color background;
  final Color surface;
  final Color text;
  final Color muted;
  final Color verseNumber;
  final Color divider;
  final Color highlight;
  final Color border;

  const AppColors._({
    required this.background,
    required this.surface,
    required this.text,
    required this.muted,
    required this.verseNumber,
    required this.divider,
    required this.highlight,
    required this.border,
  });

  static const light = AppColors._(
    background: _lightBg,
    surface: _lightBg,
    text: _lightText,
    muted: _lightMuted,
    verseNumber: _lightVerseNum,
    divider: _lightDivider,
    highlight: _lightHighlight,
    border: _lightBorder,
  );

  static const dark = AppColors._(
    background: _darkBg,
    surface: _darkSurface,
    text: _darkText,
    muted: _darkMuted,
    verseNumber: _darkVerseNum,
    divider: _darkDivider,
    highlight: _darkHighlight,
    border: _darkBorder,
  );

  static AppColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

ThemeData buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final bg = isDark ? _darkBg : _lightBg;
  final text = isDark ? _darkText : _lightText;
  final muted = isDark ? _darkMuted : _lightMuted;
  final surface = isDark ? _darkSurface : _lightBg;

  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: text,
      onPrimary: bg,
      secondary: muted,
      onSecondary: bg,
      error: Colors.red,
      onError: Colors.white,
      surface: surface,
      onSurface: text,
    ),
    scaffoldBackgroundColor: bg,
    // fontFamily: 'NotoSansSC', // uncomment after adding font to assets/fonts/
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: text,
        letterSpacing: -0.3,
      ),
    ),
    textTheme: TextTheme(
      bodyLarge: TextStyle(fontSize: 20, height: 1.9, letterSpacing: 0.2, color: text),
      bodyMedium: TextStyle(fontSize: 16, height: 1.6, color: text),
      bodySmall: TextStyle(fontSize: 12, color: muted),
      titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: text, letterSpacing: -0.3),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: text),
    ),
    dividerTheme: DividerThemeData(
      color: isDark ? _darkDivider : _lightDivider,
      thickness: 0.5,
      space: 0,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
    ),
  );
}

final lightTheme = buildTheme(Brightness.light);
final darkTheme = buildTheme(Brightness.dark);
