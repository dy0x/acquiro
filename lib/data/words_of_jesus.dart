import 'package:material_ui/material_ui.dart';
import '../models/verse.dart';
import 'bsb_words_data.dart';
import 'kjv_words_data.dart';
import '../models/language.dart';
import 'preferences.dart';

List<TextRange> bsbSpeechRanges(Verse? verse) {
  return _speechRanges(verse, bsbWordsData);
}

List<TextRange> kjvSpeechRanges(Verse? verse) =>
    _speechRanges(verse, kjvWordsData);

List<TextRange> englishSpeechRanges(
  EnglishBibleVersion version,
  Verse? verse,
) => switch (version) {
  EnglishBibleVersion.bsb => bsbSpeechRanges(verse),
  EnglishBibleVersion.kjv => kjvSpeechRanges(verse),
  _ => const [],
};

List<TextRange> _speechRanges(Verse? verse, Map<String, List<dynamic>> data) {
  if (verse == null) return const [];
  final entry = data['${verse.bookAbbr} ${verse.chapter}:${verse.verse}'];
  if (entry == null || entry[0] != verse.text) return const [];
  return (entry[1] as List)
      .map((r) => TextRange(start: r[0] as int, end: r[1] as int))
      .toList();
}

Color? wordsOfJesusColor(WordsOfJesusMode mode, Brightness brightness) =>
    switch (mode) {
      WordsOfJesusMode.off => null,
      WordsOfJesusMode.red =>
        brightness == Brightness.dark
            ? const Color(0xFFFF9494)
            : const Color(0xFF9B2020),
      WordsOfJesusMode.blue =>
        brightness == Brightness.dark
            ? const Color(0xFF91BBFF)
            : const Color(0xFF164E9B),
    };
