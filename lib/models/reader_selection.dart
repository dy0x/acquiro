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
  final String? sourceId;
  final String? sourceLabel;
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
    this.sourceId,
    this.sourceLabel,
    this.bookAbbr = '',
    this.chapter = 0,
    this.verse = 0,
    required this.language,
    required this.anchorPosition,
  });

  String get reading => entry.reading;
  List<String> get glosses {
    if (language != TargetLanguage.chineseCUV ||
        !hasBibleReference ||
        selectedText != entry.term ||
        (entry.term != '圣经' && entry.term != '聖經')) {
      return entry.glosses;
    }
    const scriptureSense = '(Christianity, Judaism) the holy scriptures';
    if (!entry.glosses.contains(scriptureSense)) return entry.glosses;
    return [
      scriptureSense,
      ...entry.glosses.where((gloss) => gloss != scriptureSense),
    ];
  }

  List<String> get dictionaryGlosses => [
    ...glosses,
    for (final alternative in entry.alternatives)
      '${alternative.reading}: ${alternative.glosses.join('; ')}',
  ];

  List<DictionaryFrequency> get frequencies => entry.frequencies;
  DictionaryFrequency? get frequency => entry.frequency;

  bool get isTranscript => sourceId != null;

  bool get hasBibleReference =>
      !isTranscript && bookAbbr.isNotEmpty && chapter > 0 && verse > 0;

  String get verseRef =>
      isTranscript ? sourceLabel ?? 'Transcript' : '$bookAbbr.$chapter:$verse';

  String get cacheKey => [
    language.name,
    isTranscript ? 'transcript' : 'bible',
    sourceId ?? bookAbbr,
    if (!isTranscript) chapter,
    if (!isTranscript) verse,
    if (isTranscript) verseContext,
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
    String? sourceId,
    String? sourceLabel,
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
      sourceId: sourceId ?? this.sourceId,
      sourceLabel: sourceLabel ?? this.sourceLabel,
      bookAbbr: bookAbbr ?? this.bookAbbr,
      chapter: chapter ?? this.chapter,
      verse: verse ?? this.verse,
      language: language ?? this.language,
      anchorPosition: anchorPosition ?? this.anchorPosition,
    );
  }
}
