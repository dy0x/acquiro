import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/bible_repository.dart' show BibleLanguage;
import '../models/language.dart';
import '../models/ai_configuration.dart';

final targetLanguageProvider = StateProvider<TargetLanguage>(
  (ref) => TargetLanguage.chineseCUV,
);

final nativeLanguageProvider = StateProvider<NativeLanguage>(
  (ref) => NativeLanguage.english,
);

final englishBibleVersionsProvider = StateProvider<List<EnglishBibleVersion>>(
  (ref) => const [EnglishBibleVersion.kjv],
);

final englishBibleVersionOrderProvider =
    StateProvider<List<EnglishBibleVersion>>(
      (ref) => List.of(EnglishBibleVersion.values),
    );

final englishBibleVersionProvider = StateProvider<EnglishBibleVersion>(
  (ref) => ref.watch(englishBibleVersionsProvider).first,
);

final readingModeProvider = StateProvider<ReadingMode>(
  (ref) => ReadingMode.verse,
);

enum ReaderFontStyle { sans, serif }

final fontStyleProvider = StateProvider<ReaderFontStyle>(
  (ref) => ReaderFontStyle.sans,
);

final fontSizeProvider = StateProvider<double>((ref) => 20.0);
final englishFontSizeProvider = StateProvider<double>((ref) => 16.0);

enum AppThemeMode { system, light, sepia, dark, amoled }

final appThemeModeProvider = StateProvider<AppThemeMode>(
  (ref) => AppThemeMode.system,
);

final parallelModeProvider = StateProvider<bool>((ref) => false);
final showPinyinProvider = StateProvider<bool>((ref) => false);
final toneColoringProvider = StateProvider<bool>((ref) => false);

final blurTranslationProvider = StateProvider<bool>((ref) => false);

final aiProviderProvider = StateProvider<AiProvider>((ref) => AiProvider.apple);
final deepSeekApiKeyProvider = StateProvider<String>((ref) => '');
final openAiModelProvider = StateProvider<String>((ref) => 'gpt-5.4-mini');
final deepSeekModelProvider = StateProvider<String>((ref) => 'deepseek-flash');

final openAiApiKeyProvider = StateProvider<String>((ref) => '');
final esvApiKeyProvider = StateProvider<String>((ref) => '');
final premiumEnabledProvider = StateProvider<bool>((ref) => false);

final premiumEnabledForEnglishVersionProvider =
    Provider.family<bool, EnglishBibleVersion>((ref, version) {
      if (!version.isPremium) return true;
      return ref.watch(premiumEnabledProvider);
    });

final englishVersionConfiguredProvider =
    Provider.family<bool, EnglishBibleVersion>((ref, version) {
      if (!version.isRemote) return true;
      return ref.watch(esvApiKeyProvider).trim().isNotEmpty;
    });

final englishVersionAvailableProvider =
    Provider.family<bool, EnglishBibleVersion>((ref, version) {
      return ref.watch(premiumEnabledForEnglishVersionProvider(version)) &&
          ref.watch(englishVersionConfiguredProvider(version));
    });

extension TargetLanguageBible on TargetLanguage {
  BibleLanguage get bibleLanguage => switch (this) {
    TargetLanguage.chineseCUV => BibleLanguage.chinese,
    TargetLanguage.latin => BibleLanguage.latin,
    TargetLanguage.ancientGreek => BibleLanguage.greek,
    _ => BibleLanguage.chinese,
  };

  bool get hasDictionary => switch (this) {
    TargetLanguage.chineseCUV => true,
    TargetLanguage.latin => true,
    TargetLanguage.ancientGreek => true,
    _ => false,
  };
}

extension NativeLanguageBible on NativeLanguage {
  BibleLanguage? localBibleLanguageFor(EnglishBibleVersion version) =>
      switch (version) {
        EnglishBibleVersion.kjv => BibleLanguage.englishKjv,
        EnglishBibleVersion.bsb => BibleLanguage.englishBsb,
        EnglishBibleVersion.asv => BibleLanguage.englishAsv,
        EnglishBibleVersion.douayRheims => BibleLanguage.englishDouayRheims,
        EnglishBibleVersion.esv => null,
      };
}

final transcriptFontSizeProvider = StateProvider<double>((ref) => 20.0);
final transcriptEnglishFontSizeProvider = StateProvider<double>((ref) => 16.0);
final transcriptShowPinyinProvider = StateProvider<bool>((ref) => false);
final transcriptToneColoringProvider = StateProvider<bool>((ref) => false);
final transcriptShowTranslationProvider = StateProvider<bool>((ref) => false);

enum TranscriptTranslationMode { fast, fluent }

final transcriptTranslationModeProvider =
    StateProvider<TranscriptTranslationMode>(
      (ref) => TranscriptTranslationMode.fast,
    );

final readerGuidanceDismissedProvider = StateProvider<bool>((ref) => false);
