import 'dart:ui';

import 'dictionary_entry.dart';
import 'language.dart';

class ReaderSelection {
  final DictionaryEntry entry;
  final String selectedText;
  final String? verseContext;
  final String bookAbbr;
  final int chapter;
  final int verse;
  final TargetLanguage language;
  final Offset anchorPosition;

  const ReaderSelection({
    required this.entry,
    required this.selectedText,
    required this.verseContext,
    required this.bookAbbr,
    required this.chapter,
    required this.verse,
    required this.language,
    required this.anchorPosition,
  });

  String get reading => entry.reading;
  List<String> get glosses => entry.glosses;

  String get verseRef => '$bookAbbr.$chapter:$verse';

  String get cacheKey => [
        language.name,
        bookAbbr,
        chapter,
        verse,
        selectedText,
      ].join('|');

  ReaderSelection copyWith({
    DictionaryEntry? entry,
    String? selectedText,
    String? verseContext,
    String? bookAbbr,
    int? chapter,
    int? verse,
    TargetLanguage? language,
    Offset? anchorPosition,
  }) {
    return ReaderSelection(
      entry: entry ?? this.entry,
      selectedText: selectedText ?? this.selectedText,
      verseContext: verseContext ?? this.verseContext,
      bookAbbr: bookAbbr ?? this.bookAbbr,
      chapter: chapter ?? this.chapter,
      verse: verse ?? this.verse,
      language: language ?? this.language,
      anchorPosition: anchorPosition ?? this.anchorPosition,
    );
  }
}
