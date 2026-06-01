import 'dart:ui';

import 'dictionary_entry.dart';
import 'language.dart';

class ReaderSelection {
  final DictionaryEntry entry;
  final String selectedText;
  final int tokenIndex;
  final String? verseContext;
  final int? verseContextSelectionStart;
  final int? verseContextSelectionEnd;
  final String bookAbbr;
  final int chapter;
  final int verse;
  final TargetLanguage language;
  final Offset anchorPosition;

  const ReaderSelection({
    required this.entry,
    required this.selectedText,
    this.tokenIndex = 0,
    required this.verseContext,
    this.verseContextSelectionStart,
    this.verseContextSelectionEnd,
    required this.bookAbbr,
    required this.chapter,
    required this.verse,
    required this.language,
    required this.anchorPosition,
  });

  String get reading => entry.reading;
  List<String> get glosses => entry.glosses;
  List<DictionaryFrequency> get frequencies => entry.frequencies;
  DictionaryFrequency? get frequency => entry.frequency;

  String get verseRef => '$bookAbbr.$chapter:$verse';

  String get cacheKey => [
    language.name,
    bookAbbr,
    chapter,
    verse,
    tokenIndex,
    selectedText,
  ].join('|');

  ReaderSelection copyWith({
    DictionaryEntry? entry,
    String? selectedText,
    int? tokenIndex,
    String? verseContext,
    int? verseContextSelectionStart,
    int? verseContextSelectionEnd,
    String? bookAbbr,
    int? chapter,
    int? verse,
    TargetLanguage? language,
    Offset? anchorPosition,
  }) {
    return ReaderSelection(
      entry: entry ?? this.entry,
      selectedText: selectedText ?? this.selectedText,
      tokenIndex: tokenIndex ?? this.tokenIndex,
      verseContext: verseContext ?? this.verseContext,
      verseContextSelectionStart:
          verseContextSelectionStart ?? this.verseContextSelectionStart,
      verseContextSelectionEnd:
          verseContextSelectionEnd ?? this.verseContextSelectionEnd,
      bookAbbr: bookAbbr ?? this.bookAbbr,
      chapter: chapter ?? this.chapter,
      verse: verse ?? this.verse,
      language: language ?? this.language,
      anchorPosition: anchorPosition ?? this.anchorPosition,
    );
  }
}
