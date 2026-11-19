import '../data/preferences.dart';
import '../models/language.dart';

/// The iOS system font (SF Pro). Elsewhere it falls back to the platform
/// default.
const systemFontFamily = 'CupertinoSystemText';

/// Chinese uses the bundled Noto SC fonts.
String chineseFontFamily(ReaderFontStyle style) =>
    style == ReaderFontStyle.serif ? 'NotoSerifSC' : 'NotoSansSC';

/// English, Latin and Greek use Apple fonts, never the Chinese ones: Noto
/// SC sets quotes, bullets, ellipses and the Greek middle dot a full
/// character wide, and lacks accented Greek. Charter covers every
/// character in the bundled English, Latin and Greek texts. SF Pro has no
/// polytonic Greek, so Greek sans uses Helvetica Neue.
String latinFontFamily(ReaderFontStyle style, {bool greek = false}) =>
    switch (style) {
      ReaderFontStyle.serif => 'Charter',
      ReaderFontStyle.sans => greek ? 'Helvetica Neue' : systemFontFamily,
    };

/// Used if the first choice is missing; each covers the same texts.
List<String> latinFontFallback(ReaderFontStyle style) =>
    style == ReaderFontStyle.serif
    ? const ['Iowan Old Style', 'Times New Roman']
    : const ['Helvetica Neue'];

/// The family for reading text in [language].
String readerFontFamily(TargetLanguage language, ReaderFontStyle style) =>
    language == TargetLanguage.chineseCUV
    ? chineseFontFamily(style)
    : latinFontFamily(style, greek: language == TargetLanguage.ancientGreek);
