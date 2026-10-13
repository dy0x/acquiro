import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ReaderSelection transcript(String sourceId, String text) => ReaderSelection(
    entry: const DictionaryEntry(term: '神', reading: '', glosses: ['God']),
    selectedText: '神',
    verseContext: text,
    sourceId: sourceId,
    sourceLabel: 'Morning sermon',
    language: TargetLanguage.chineseCUV,
    anchorPosition: Offset.zero,
  );

  test('transcript identity has no Bible reference and survives updates', () {
    final selection = transcript('session/segment', '神爱世人');
    expect(selection.isTranscript, isTrue);
    expect(selection.hasBibleReference, isFalse);
    expect(selection.verseRef, 'Morning sermon');
    final moved = selection.copyWith(anchorPosition: const Offset(1, 2));
    expect(moved.sourceId, selection.sourceId);
    expect(moved.cacheKey, selection.cacheKey);
  });

  test('cached explanations distinguish sessions and corrected passages', () {
    final first = transcript('one/segment', '神爱世人');
    final second = transcript('two/segment', '神爱世人');
    final corrected = first.copyWith(verseContext: '神爱我们');
    expect(first.cacheKey, isNot(second.cacheKey));
    expect(first.cacheKey, isNot(corrected.cacheKey));
    final bible = ReaderSelection(
      entry: first.entry,
      selectedText: first.selectedText,
      verseContext: first.verseContext,
      bookAbbr: 'John',
      chapter: 3,
      verse: 16,
      language: first.language,
      anchorPosition: Offset.zero,
    );
    expect(bible.isTranscript, isFalse);
    expect(bible.hasBibleReference, isTrue);
    expect(bible.verseRef, 'John.3:16');
    expect(first.cacheKey, isNot(bible.cacheKey));
  });
}
