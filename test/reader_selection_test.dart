import 'dart:io';
import 'package:acquiro/data/dictionary_loader.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'bundled Matthew selection leads with scriptures and retains other senses',
    () {
      final files =
          Directory('assets/data/cedict_yomitan')
              .listSync()
              .whereType<File>()
              .where((f) => f.path.split('/').last.startsWith('term_bank_'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      final index = DictionaryLoader.buildIndex(
        files.map((f) => f.readAsStringSync()).toList(),
      );
      final verse = File('assets/data/CUVS.txt')
          .readAsLinesSync()
          .firstWhere((line) => line.startsWith('Matt.22:29 '))
          .substring('Matt.22:29 '.length)
          .replaceAll(' ', '');
      final entry = SegmentationService(
        index,
      ).segment(verse).firstWhere((segment) => segment.text == '圣经').entry!;
      final selection = ReaderSelection(
        entry: entry,
        selectedText: '圣经',
        verseContext: verse,
        bookAbbr: 'Matt',
        chapter: 22,
        verse: 29,
        language: TargetLanguage.chineseCUV,
        anchorPosition: Offset.zero,
      );
      expect(
        selection.glosses.first,
        '(Christianity, Judaism) the holy scriptures',
      );
      expect(selection.glosses, contains('the Confucian classics'));
      expect(selection.reading, 'shèngjīng');
      expect(selection.copyWith(sourceId: 'transcript').glosses, entry.glosses);
      expect(selection.copyWith(selectedText: 'other').glosses, entry.glosses);
    },
  );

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
