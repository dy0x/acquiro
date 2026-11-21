import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/preferences.dart';

// ── Palettes ─────────────────────────────────────────────────────────────────

// Light
const _lBg = Color(0xFFFFFFFF);
const _lText = Color(0xFF1C1C1E);
const _lMuted = Color(0xFF68686D);
const _lVerseNum = Color(0xFF68686D);
const _lDivider = Color(0xFFF2F2F7);
const _lHighlight = Color(0xFFEEF0F5);
const _lBorder = Color(0xFFE5E5EA);
const _lFreqBible = Color(0xFF9B7D2F);
const _lFreqCorpus = Color(0xFF2F6F9B);

// Sepia (paperwhite)
const _sBg = Color(0xFFF5EDD6);
const _sSurface = Color(0xFFEFE4C5);
const _sText = Color(0xFF2C1A0E);
const _sMuted = Color(0xFF70583E);
const _sVerseNum = Color(0xFF70583E);
const _sDivider = Color(0xFFE3D5B5);
const _sHighlight = Color(0xFFE8D9A8);
const _sBorder = Color(0xFFD9C89A);
const _sFreqBible = Color(0xFF8E6B21);
const _sFreqCorpus = Color(0xFF2F6880);

// Dark
const _dBg = Color(0xFF0E0E10);
const _dSurface = Color(0xFF1C1C1E);
const _dText = Color(0xFFECECF0);
const _dMuted = Color(0xFF99999E);
const _dVerseNum = Color(0xFF99999E);
const _dDivider = Color(0xFF2C2C2E);
const _dHighlight = Color(0xFF2C2C3A);
const _dBorder = Color(0xFF2C2C2E);
const _dFreqBible = Color(0xFFE0B84F);
const _dFreqCorpus = Color(0xFF6DB7E8);

// AMOLED (true black)
const _aBg = Color(0xFF000000);
const _aSurface = Color(0xFF0A0A0A);
const _aText = Color(0xFFECECF0);
const _aMuted = Color(0xFF99999E);
const _aVerseNum = Color(0xFF99999E);
const _aDivider = Color(0xFF1C1C1E);
const _aHighlight = Color(0xFF1A1A2E);
const _aBorder = Color(0xFF1C1C1E);
const _aFreqBible = Color(0xFFE0B84F);
const _aFreqCorpus = Color(0xFF6DB7E8);

// ── AppColors ThemeExtension ──────────────────────────────────────────────────

class AppColors extends ThemeExtension<AppColors> {
  final Color background;
  final Color surface;
  final Color text;
  final Color muted;
  final Color verseNumber;
  final Color divider;
  final Color highlight;
  Color get searchHighlight => background.computeLuminance() < 0.1
      ? const Color(0xFF342B00)
      : const Color(0xFFFFF4CC);
  final Color border;

  /// Cell fill for inset grouped lists; light mode needs a tint because its
  /// surface matches the page.
  Color get groupedFill => surface == background ? divider : surface;
  final Color frequencyBible;
  final Color frequencyCorpus;

  /// Tappable and selected things: the passage title, EN, the selected word
  /// and active controls.
  final Color accent;
  // Dark pages need a stronger wash for a selection to stay visible.
  Color get accentWash =>
      accent.withAlpha(background.computeLuminance() < 0.1 ? 56 : 31);
  Color get accentLine => accent.withAlpha(128);

  const AppColors._({
    required this.background,
    required this.surface,
    required this.text,
    required this.muted,
    required this.verseNumber,
    required this.divider,
    required this.highlight,
    required this.border,
    required this.frequencyBible,
    required this.frequencyCorpus,
    required this.accent,
  });

  static const light = AppColors._(
    background: _lBg,
    surface: _lBg,
    text: _lText,
    muted: _lMuted,
    verseNumber: _lVerseNum,
    divider: _lDivider,
    highlight: _lHighlight,
    border: _lBorder,
    frequencyBible: _lFreqBible,
    frequencyCorpus: _lFreqCorpus,
    accent: _lText,
  );

  static const sepia = AppColors._(
    background: _sBg,
    surface: _sSurface,
    text: _sText,
    muted: _sMuted,
    verseNumber: _sVerseNum,
    divider: _sDivider,
    highlight: _sHighlight,
    border: _sBorder,
    frequencyBible: _sFreqBible,
    frequencyCorpus: _sFreqCorpus,
    accent: _sText,
  );

  static const dark = AppColors._(
    background: _dBg,
    surface: _dSurface,
    text: _dText,
    muted: _dMuted,
    verseNumber: _dVerseNum,
    divider: _dDivider,
    highlight: _dHighlight,
    border: _dBorder,
    frequencyBible: _dFreqBible,
    frequencyCorpus: _dFreqCorpus,
    accent: _dText,
  );

  static const amoled = AppColors._(
    background: _aBg,
    surface: _aSurface,
    text: _aText,
    muted: _aMuted,
    verseNumber: _aVerseNum,
    divider: _aDivider,
    highlight: _aHighlight,
    border: _aBorder,
    frequencyBible: _aFreqBible,
    frequencyCorpus: _aFreqCorpus,
    accent: _aText,
  );

  Color toneColor(int tone) {
    final isDark = background.computeLuminance() < 0.1;
    return switch (tone) {
      1 => isDark ? const Color(0xFFFF7878) : const Color(0xFFBD3038),
      2 => isDark ? const Color(0xFFFFD65A) : const Color(0xFF8A6A00),
      3 => isDark ? const Color(0xFF74D68A) : const Color(0xFF287C3E),
      4 => isDark ? const Color(0xFF7DB5FF) : const Color(0xFF2864BC),
      5 => isDark ? const Color(0xFFAAAAAE) : const Color(0xFF68686C),
      _ => text,
    };
  }

  static AppColors forMode(AppThemeMode mode) => switch (mode) {
    AppThemeMode.light => light,
    AppThemeMode.sepia => sepia,
    AppThemeMode.dark => dark,
    AppThemeMode.amoled => amoled,
    AppThemeMode.system => light, // resolved at runtime via ThemeMode.system
  };

  /// Each accent has a deeper shade for white and sepia pages and a lighter
  /// one for dark and black, keeping at least 4.5:1 against the page.
  static Color accentFor(AppAccent accent, AppThemeMode mode) {
    final page = forMode(mode);
    final sepia = mode == AppThemeMode.sepia;
    final dark = mode == AppThemeMode.dark || mode == AppThemeMode.amoled;
    return switch (accent) {
      AppAccent.ink => page.text,
      AppAccent.plum =>
        dark
            ? const Color(0xFFD6A2C8)
            : sepia
            ? const Color(0xFF74355F)
            : const Color(0xFF7A3E6E),
      AppAccent.teal =>
        dark
            ? const Color(0xFF7CC6CC)
            : sepia
            ? const Color(0xFF155E65)
            : const Color(0xFF16676F),
      AppAccent.umber =>
        dark
            ? const Color(0xFFE1A57E)
            : sepia
            ? const Color(0xFF7C3F20)
            : const Color(0xFF8A4A28),
      AppAccent.slate =>
        dark
            ? const Color(0xFFAEB8CC)
            : sepia
            ? const Color(0xFF454C5C)
            : const Color(0xFF4A5468),
    };
  }

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  @override
  AppColors copyWith({
    Color? background,
    Color? surface,
    Color? text,
    Color? muted,
    Color? verseNumber,
    Color? divider,
    Color? highlight,
    Color? border,
    Color? frequencyBible,
    Color? frequencyCorpus,
    Color? accent,
  }) => AppColors._(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    text: text ?? this.text,
    muted: muted ?? this.muted,
    verseNumber: verseNumber ?? this.verseNumber,
    divider: divider ?? this.divider,
    highlight: highlight ?? this.highlight,
    border: border ?? this.border,
    frequencyBible: frequencyBible ?? this.frequencyBible,
    frequencyCorpus: frequencyCorpus ?? this.frequencyCorpus,
    accent: accent ?? this.accent,
  );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    return AppColors._(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      verseNumber: Color.lerp(verseNumber, other.verseNumber, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      highlight: Color.lerp(highlight, other.highlight, t)!,
      border: Color.lerp(border, other.border, t)!,
      frequencyBible: Color.lerp(frequencyBible, other.frequencyBible, t)!,
      frequencyCorpus: Color.lerp(frequencyCorpus, other.frequencyCorpus, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
    );
  }
}

// ── ThemeData builder ─────────────────────────────────────────────────────────

ThemeData buildTheme(AppThemeMode mode, [AppAccent accent = AppAccent.ink]) {
  final c = AppColors.forMode(
    mode,
  ).copyWith(accent: AppColors.accentFor(accent, mode));
  final isDark = mode == AppThemeMode.dark || mode == AppThemeMode.amoled;
  final brightness = isDark ? Brightness.dark : Brightness.light;

  return ThemeData(
    brightness: brightness,
    extensions: [c],
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: c.background,
      secondary: c.muted,
      onSecondary: c.background,
      error: isDark ? const Color(0xFFFF453A) : const Color(0xFFD70015),
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.text,
    ),
    scaffoldBackgroundColor: c.background,
    // iOS shows a soft press highlight, not a Material ripple.
    splashFactory: NoSplash.splashFactory,
    highlightColor: c.text.withAlpha(isDark ? 28 : 18),
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: c.text,
        letterSpacing: -0.3,
      ),
    ),
    textTheme: TextTheme(
      bodyLarge: TextStyle(
        fontSize: 20,
        height: 1.9,
        letterSpacing: 0.2,
        color: c.text,
      ),
      bodyMedium: TextStyle(fontSize: 16, height: 1.6, color: c.text),
      bodySmall: TextStyle(fontSize: 12, color: c.muted),
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: c.text,
        letterSpacing: -0.3,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: c.text,
      ),
    ),
    dividerTheme: DividerThemeData(color: c.border, thickness: 0.5, space: 0),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: TextStyle(fontSize: 15, color: c.text),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 15, color: c.text),
      ),
    ),
    // Every sheet shares the lookup panel's corners and clips its content.
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
  );
}
