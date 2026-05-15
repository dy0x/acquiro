import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/preferences.dart';
import 'models/language.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        appThemeModeProvider.overrideWith(
          (ref) =>
              AppThemeMode.values[prefs.getInt('themeMode') ??
                  AppThemeMode.system.index],
        ),
        targetLanguageProvider.overrideWith(
          (ref) =>
              TargetLanguage.values[prefs.getInt('targetLang') ??
                  TargetLanguage.chineseCUV.index],
        ),
        englishBibleVersionProvider.overrideWith(
          (ref) =>
              EnglishBibleVersion.values[prefs.getInt('englishBibleVersion') ??
                  EnglishBibleVersion.kjv.index],
        ),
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
        fontSizeProvider.overrideWith(
          (ref) => prefs.getDouble('fontSize') ?? 20.0,
        ),
        parallelModeProvider.overrideWith(
          (ref) => prefs.getBool('parallelMode') ?? false,
        ),
        blurTranslationProvider.overrideWith(
          (ref) => prefs.getBool('blurTranslation') ?? false,
        ),
        openAiApiKeyProvider.overrideWith(
          (ref) => prefs.getString('openAiApiKey') ?? '',
        ),
        premiumEnabledProvider.overrideWith(
          (ref) => prefs.getBool('premiumEnabled') ?? false,
        ),
      ],
      observers: [_PrefsObserver(prefs)],
      child: const AcquiroApp(),
    ),
  );
}

class _PrefsObserver extends ProviderObserver {
  final SharedPreferences _prefs;

  _PrefsObserver(this._prefs);

  @override
  void didUpdateProvider(
    ProviderBase<Object?> provider,
    Object? previousValue,
    Object? newValue,
    ProviderContainer container,
  ) {
    if (provider == appThemeModeProvider) {
      _prefs.setInt('themeMode', (newValue as AppThemeMode).index);
    } else if (provider == targetLanguageProvider) {
      _prefs.setInt('targetLang', (newValue as TargetLanguage).index);
    } else if (provider == englishBibleVersionProvider) {
      _prefs.setInt(
        'englishBibleVersion',
        (newValue as EnglishBibleVersion).index,
      );
    } else if (provider == readingModeProvider) {
      _prefs.setInt('readingMode', (newValue as ReadingMode).index);
    } else if (provider == fontStyleProvider) {
      _prefs.setInt('fontStyle', (newValue as ReaderFontStyle).index);
    } else if (provider == fontSizeProvider) {
      _prefs.setDouble('fontSize', newValue as double);
    } else if (provider == parallelModeProvider) {
      _prefs.setBool('parallelMode', newValue as bool);
    } else if (provider == blurTranslationProvider) {
      _prefs.setBool('blurTranslation', newValue as bool);
    } else if (provider == openAiApiKeyProvider) {
      _prefs.setString('openAiApiKey', newValue as String);
    } else if (provider == premiumEnabledProvider) {
      _prefs.setBool('premiumEnabled', newValue as bool);
    }
  }
}
