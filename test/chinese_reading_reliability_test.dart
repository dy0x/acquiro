import 'dart:io';

import 'package:acquiro/data/bible_parser.dart';
import 'package:acquiro/data/dictionary_loader.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/verse.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, DictionaryEntry> dictionary;
  late Map<String, List<Verse>> books;
  late SegmentationService segmenter;

  setUpAll(() {
    final banks =
        Directory('assets/data/cedict_yomitan')
            .listSync()
            .whereType<File>()
            .where((file) => file.path.contains('term_bank_'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    dictionary = DictionaryLoader.buildIndex(
      banks.map((file) => file.readAsStringSync()).toList(),
    );
    segmenter = SegmentationService(dictionary);
    books = BibleParser.parse(File('assets/data/CUVS.txt').readAsStringSync());
  });

  test('Israel and Israelite lookups survive real passage segmentation', () {
    for (final (book, chapter, verse, term, gloss) in [
      ('Gen', 32, 28, '以色列', 'Israel'),
      ('Exod', 1, 1, '以色列', 'Israel'),
      ('Exod', 14, 29, '以色列人', 'an Israelite'),
    ]) {
      final text = books[book]!
          .firstWhere((v) => v.chapter == chapter && v.verse == verse)
          .text;
      final token = segmenter.segment(text).singleWhere((s) => s.text == term);
      expect(
        token.entry?.glosses,
        contains(gloss),
        reason: '$book $chapter:$verse',
      );
      expect(token.entry?.reading, dictionary[term]!.reading);
    }
  });

  test('Micah 6:8 uses the action reading of 行 in 行公义', () {
    final text = books['Mic']!
        .firstWhere((v) => v.chapter == 6 && v.verse == 8)
        .text;
    final token = segmenter.segment(text).singleWhere((s) => s.text == '行');
    expect(token.entry?.reading, 'xíng');
    expect(token.entry?.glosses, contains('to perform'));
    final bank = segmenter.segment('银行').single;
    expect(bank.text, '银行');
    expect(bank.entry?.reading, 'yínháng');
  });

  test('every bundled CUV verse survives segmentation without text loss', () {
    for (final verses in books.values) {
      for (final verse in verses) {
        final segments = segmenter.segment(verse.text);
        expect(
          segments.map((s) => s.text).join(),
          verse.text,
          reason: '${verse.bookAbbr} ${verse.chapter}:${verse.verse}',
        );
        expect(segments.every((s) => s.text.isNotEmpty), isTrue);
      }
    }
  });
}
