import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'services/credential_store.dart';
import 'data/preferences.dart';
import 'data/saved_verses_provider.dart';
import 'data/search_history_provider.dart';
import 'models/saved_verse.dart';
import 'data/reader_bookmarks_provider.dart';
import 'models/language.dart';
import 'models/ai_configuration.dart';
import 'models/reader_bookmark.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final notice = await rootBundle.loadString(
      'assets/legal/kjv-speech-notice.txt',
    );
    final license = await rootBundle.loadString('assets/legal/kjv-gpl-2.0.txt');
    yield LicenseEntryWithLineBreaks([
      'KJV speech annotations (CrossWire)',
    ], '$notice\n\n$license');
  });
  final prefs = await SharedPreferences.getInstance();
  await clearRemovedEnglishVersionCredentials(prefs);

  final credentials = CredentialStore();
  var credentialsCleared = false;
  var credentialError = false;
  var openAiKey = '';
  var deepSeekKey = '';
  try {
    credentialsCleared = await clearPlaintextCredentials(prefs);
    openAiKey = await credentials.read('openAiApiKey');
    deepSeekKey = await credentials.read('deepSeekApiKey');
  } catch (_) {
    credentialError = true;
  }

  runApp(
    ProviderScope(
      overrides: [
        credentialStoreProvider.overrideWithValue(credentials),
        credentialStorageErrorProvider.overrideWith((ref) => credentialError),
        credentialsClearedProvider.overrideWith((ref) => credentialsCleared),
        transcriptFontSizeProvider.overrideWith(
          (ref) => prefs.getDouble('transcriptFontSize') ?? 20.0,
        ),
        transcriptEnglishFontSizeProvider.overrideWith(
          (ref) => prefs.getDouble('transcriptEnglishFontSize') ?? 16.0,
        ),
        transcriptShowPinyinProvider.overrideWith(
          (ref) => prefs.getBool('transcriptShowPinyin') ?? false,
        ),
        transcriptToneColoringProvider.overrideWith(
          (ref) => prefs.getBool('transcriptToneColoring') ?? false,
        ),
        transcriptTranslationModeProvider.overrideWith(
          (ref) => prefs.getString('transcriptTranslationMode') == 'fluent'
              ? TranscriptTranslationMode.fluent
              : TranscriptTranslationMode.fast,
        ),
        transcriptShowTranslationProvider.overrideWith(
          (ref) => prefs.getBool('transcriptShowTranslation') ?? false,
        ),
        wordsOfJesusModeProvider.overrideWith(
          (ref) => loadWordsOfJesusMode(prefs.getString('wordsOfJesusMode')),
        ),
        appThemeModeProvider.overrideWith(
          (ref) =>
              AppThemeMode.values[prefs.getInt('themeMode') ??
                  AppThemeMode.system.index],
        ),
        appAccentProvider.overrideWith(
          (ref) => AppAccent.values.firstWhere(
            (accent) => accent.name == prefs.getString('accent'),
            orElse: () => AppAccent.teal,
          ),
        ),
        targetLanguageProvider.overrideWith(
          (ref) =>
              TargetLanguage.values[prefs.getInt('targetLang') ??
                  TargetLanguage.chineseCUV.index],
        ),
        englishBibleVersionsProvider.overrideWith(
          (ref) => loadEnglishBibleVersions(prefs),
        ),
        englishBibleVersionOrderProvider.overrideWith((ref) {
          final names = prefs.getStringList('englishBibleVersionOrder');
          return [
            if (names != null)
              ...names
                  .expand(
                    (name) => EnglishBibleVersion.values.where(
                      (version) => version.name == name,
                    ),
                  )
                  .toSet(),
            ...EnglishBibleVersion.values.where(
              (version) => !(names?.contains(version.name) ?? false),
            ),
          ];
        }),
        readingModeProvider.overrideWith(
          (ref) =>
              ReadingMode.values[prefs.getInt('readingMode') ??
                  ReadingMode.verse.index],
        ),
        fontStyleProvider.overrideWith(
          (ref) =>
              ReaderFontStyle.values[prefs.getInt('fontStyle') ??
                  ReaderFontStyle.sans.index],
        ),
        englishFontSizeProvider.overrideWith(
          (ref) => prefs.getDouble('englishFontSize') ?? 16.0,
        ),
        fontSizeProvider.overrideWith(
          (ref) => prefs.getDouble('fontSize') ?? 20.0,
        ),
        readerGuidanceDismissedProvider.overrideWith(
          (ref) => prefs.getBool('readerGuidanceDismissed') ?? false,
        ),
        parallelModeProvider.overrideWith(
          (ref) => prefs.getBool('parallelMode') ?? false,
        ),
        showPinyinProvider.overrideWith(
          (ref) => prefs.getBool('showPinyin') ?? false,
        ),
        toneColoringProvider.overrideWith(
          (ref) => prefs.getBool('toneColoring') ?? false,
        ),
        blurTranslationProvider.overrideWith(
          (ref) => prefs.getBool('blurTranslation') ?? false,
        ),
        aiProviderProvider.overrideWith((ref) => loadAiProvider(prefs)),
        deepSeekApiKeyProvider.overrideWith((ref) => deepSeekKey),
        openAiModelProvider.overrideWith(
          (ref) => prefs.getString('openAiModel') ?? 'gpt-5.4-mini',
        ),
        deepSeekModelProvider.overrideWith(
          (ref) => prefs.getString('deepSeekModel') ?? 'deepseek-flash',
        ),
        openAiApiKeyProvider.overrideWith((ref) => openAiKey),
        premiumEnabledProvider.overrideWith(
          (ref) => prefs.getBool('premiumEnabled') ?? false,
        ),
        savedVersesProvider.overrideWith(
          () => SavedVersesNotifier(loadSavedVerses(prefs)),
        ),
        searchHistoryProvider.overrideWith(
          () => SearchHistoryNotifier(loadSearchHistory(prefs)),
        ),
        readerBookmarksProvider.overrideWith(
          (ref) => ReaderBookmarksNotifier(_loadReaderBookmarks(prefs)),
        ),
      ],
      observers: [PrefsObserver(prefs)],
      child: const AcquiroApp(),
    ),
  );
}

Future<void> clearRemovedEnglishVersionCredentials(
  SharedPreferences prefs,
) async {
  await prefs.remove('esvApiKey');
}

AiProvider loadAiProvider(SharedPreferences prefs) {
  final saved = prefs.getString('aiProvider');
  for (final provider in AiProvider.values) {
    if (provider.name == saved) return provider;
  }
  return AiProvider.apple;
}

List<EnglishBibleVersion> loadEnglishBibleVersions(SharedPreferences prefs) {
  final names = prefs.getStringList('englishBibleVersions');
  if (names != null) {
    final versions = <EnglishBibleVersion>[];
    for (final name in names) {
      for (final version in EnglishBibleVersion.values) {
        if (version.name == name && !versions.contains(version)) {
          versions.add(version);
        }
      }
    }
    return versions.isEmpty ? [EnglishBibleVersion.kjv] : versions;
  }
  // These indices belong to the original enum, before ESV was removed.
  final version = switch (prefs.getInt('englishBibleVersion')) {
    1 => EnglishBibleVersion.asv,
    2 => EnglishBibleVersion.douayRheims,
    4 => EnglishBibleVersion.bsb,
    _ => EnglishBibleVersion.kjv,
  };
  return [version];
}

List<ReaderBookmark> _loadReaderBookmarks(SharedPreferences prefs) {
  final raw = prefs.getString('readerBookmarks');
  if (raw == null || raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded
        .map(ReaderBookmark.fromJson)
        .whereType<ReaderBookmark>()
        .take(ReaderBookmarksNotifier.maxBookmarks)
        .toList();
  } catch (_) {
    return const [];
  }
}

List<SavedVerse> loadSavedVerses(SharedPreferences prefs) {
  final raw = prefs.getString('savedVerses');
  if (raw == null) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded
        .map(SavedVerse.fromJson)
        .whereType<SavedVerse>()
        .toSet()
        .toList();
  } catch (_) {
    return const [];
  }
}

List<String> loadSearchHistory(SharedPreferences prefs) =>
    prefs.getStringList('searchHistory') ?? const [];

class PrefsObserver extends ProviderObserver {
  final SharedPreferences _prefs;

  PrefsObserver(this._prefs);

  @override
  void didUpdateProvider(
    ProviderBase<Object?> provider,
    Object? previousValue,
    Object? newValue,
    ProviderContainer container,
  ) {
    if (provider == savedVersesProvider) {
      _prefs.setString(
        'savedVerses',
        jsonEncode(
          (newValue as List<SavedVerse>)
              .map((verse) => verse.toJson())
              .toList(),
        ),
      );
      return;
    }
    if (provider == searchHistoryProvider) {
      _prefs.setStringList('searchHistory', newValue as List<String>);
      return;
    }
    if (provider == aiProviderProvider) {
      _prefs.setString('aiProvider', (newValue as AiProvider).name);
      return;
    }
    if (provider == openAiModelProvider) {
      _prefs.setString('openAiModel', newValue as String);
      return;
    }
    if (provider == deepSeekModelProvider) {
      _prefs.setString('deepSeekModel', newValue as String);
      return;
    }
    if (provider == transcriptFontSizeProvider) {
      _prefs.setDouble('transcriptFontSize', newValue as double);
      return;
    }
    if (provider == transcriptEnglishFontSizeProvider) {
      _prefs.setDouble('transcriptEnglishFontSize', newValue as double);
      return;
    }
    if (provider == transcriptShowPinyinProvider) {
      _prefs.setBool('transcriptShowPinyin', newValue as bool);
      return;
    }
    if (provider == transcriptToneColoringProvider) {
      _prefs.setBool('transcriptToneColoring', newValue as bool);
      return;
    }
    if (provider == transcriptTranslationModeProvider) {
      _prefs.setString(
        'transcriptTranslationMode',
        (newValue as TranscriptTranslationMode).name,
      );
    }
    if (provider == transcriptShowTranslationProvider) {
      _prefs.setBool('transcriptShowTranslation', newValue as bool);
      return;
    }
    if (provider == wordsOfJesusModeProvider) {
      _prefs.setString('wordsOfJesusMode', (newValue as WordsOfJesusMode).name);
    }
    if (provider == appThemeModeProvider) {
      _prefs.setInt('themeMode', (newValue as AppThemeMode).index);
    } else if (provider == appAccentProvider) {
      _prefs.setString('accent', (newValue as AppAccent).name);
    } else if (provider == targetLanguageProvider) {
      _prefs.setInt('targetLang', (newValue as TargetLanguage).index);
    } else if (provider == englishBibleVersionsProvider) {
      _prefs.setStringList(
        'englishBibleVersions',
        (newValue as List<EnglishBibleVersion>)
            .map((version) => version.name)
            .toList(),
      );
    } else if (provider == englishBibleVersionOrderProvider) {
      _prefs.setStringList(
        'englishBibleVersionOrder',
        (newValue as List<EnglishBibleVersion>)
            .map((version) => version.name)
            .toList(),
      );
    } else if (provider == readingModeProvider) {
      _prefs.setInt('readingMode', (newValue as ReadingMode).index);
    } else if (provider == fontStyleProvider) {
      _prefs.setInt('fontStyle', (newValue as ReaderFontStyle).index);
    } else if (provider == englishFontSizeProvider) {
      _prefs.setDouble('englishFontSize', newValue as double);
    } else if (provider == fontSizeProvider) {
      _prefs.setDouble('fontSize', newValue as double);
    } else if (provider == readerGuidanceDismissedProvider) {
      _prefs.setBool('readerGuidanceDismissed', newValue as bool);
    } else if (provider == parallelModeProvider) {
      _prefs.setBool('parallelMode', newValue as bool);
    } else if (provider == showPinyinProvider) {
      _prefs.setBool('showPinyin', newValue as bool);
    } else if (provider == toneColoringProvider) {
      _prefs.setBool('toneColoring', newValue as bool);
    } else if (provider == blurTranslationProvider) {
      _prefs.setBool('blurTranslation', newValue as bool);
    } else if (provider == premiumEnabledProvider) {
      _prefs.setBool('premiumEnabled', newValue as bool);
    } else if (provider == readerBookmarksProvider) {
      final bookmarks = newValue as List<ReaderBookmark>;
      _prefs.setString(
        'readerBookmarks',
        jsonEncode(bookmarks.map((bookmark) => bookmark.toJson()).toList()),
      );
    }
  }
}
