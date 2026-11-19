import 'dart:io';

import 'package:acquiro/data/bible_parser.dart';
import 'package:acquiro/data/kjv_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bundled KJV covers every CUV verse including all of Luke 24', () {
    final kjv = KjvParser.parse(File('assets/data/kjv.txt').readAsStringSync());
    final cuv = BibleParser.parse(
      File('assets/data/CUVS.txt').readAsStringSync(),
    );
    for (final book in cuv.entries) {
      expect(kjv.containsKey(book.key), isTrue, reason: book.key);
      final references = kjv[book.key]!
          .where((verse) => verse.text.isNotEmpty)
          .map((verse) => (verse.chapter, verse.verse))
          .toSet();
      expect(
        book.value
            .map((verse) => (verse.chapter, verse.verse))
            .toSet()
            .difference(references),
        isEmpty,
        reason: book.key,
      );
      expect(kjv[book.key]!.length, references.length, reason: book.key);
    }
    expect(kjv['Luke']!.where((verse) => verse.chapter == 24).length, 53);
    expect(
      kjv['Luke']!.firstWhere((v) => v.chapter == 3 && v.verse == 25).text,
      contains('Amos'),
    );
    // The Project Gutenberg licence after the last verse is not scripture.
    expect(
      kjv['Rev']!.last.text,
      'The grace of our Lord Jesus Christ be with you all. Amen.',
    );
    expect(
      kjv.values
          .expand((verses) => verses)
          .where((verse) => verse.text.contains('Gutenberg')),
      isEmpty,
    );
  });
}
