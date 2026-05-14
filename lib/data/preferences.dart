import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/bible_repository.dart' show BibleLanguage;
import '../models/language.dart';

final targetLanguageProvider =
    StateProvider<TargetLanguage>((ref) => TargetLanguage.chineseCUV);

final nativeLanguageProvider =
    StateProvider<NativeLanguage>((ref) => NativeLanguage.english);

final readingModeProvider =
    StateProvider<ReadingMode>((ref) => ReadingMode.verse);

enum ReaderFontStyle { sans, serif }

final fontStyleProvider =
    StateProvider<ReaderFontStyle>((ref) => ReaderFontStyle.sans);

final fontSizeProvider = StateProvider<double>((ref) => 20.0);

enum AppThemeMode { system, light, sepia, dark, amoled }

final appThemeModeProvider =
    StateProvider<AppThemeMode>((ref) => AppThemeMode.system);

final parallelModeProvider = StateProvider<bool>((ref) => false);

final openAiApiKeyProvider = StateProvider<String>((ref) => '');
final premiumEnabledProvider = StateProvider<bool>((ref) => false);

extension TargetLanguageBible on TargetLanguage {
  BibleLanguage get bibleLanguage => switch (this) {
        TargetLanguage.chineseCUV => BibleLanguage.chinese,
        TargetLanguage.latin => BibleLanguage.latin,
        _ => BibleLanguage.chinese,
      };

  bool get hasDictionary => switch (this) {
        TargetLanguage.chineseCUV => true,
        TargetLanguage.latin => true,
        _ => false,
      };
}

extension NativeLanguageBible on NativeLanguage {
  BibleLanguage get bibleLanguage => switch (this) {
        NativeLanguage.english => BibleLanguage.english,
      };
}
