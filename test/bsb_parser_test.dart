import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:acquiro/data/bsb_parser.dart';
import 'package:acquiro/models/book.dart';

void main() {
  test(
    'official BSB text covers every canonical book without duplicate verses',
    () {
      final books = BsbParser.parse(
        File('assets/data/bsb.txt').readAsStringSync(),
      );
      expect(books.keys.toSet(), kBookMetadata.map((b) => b.abbr).toSet());
      for (final verses in books.values) {
        expect(
          verses.map((v) => '${v.chapter}:${v.verse}').toSet().length,
          verses.length,
        );
      }
      expect(
        books['Gen']!.first.text,
        'In the beginning God created the heavens and the earth.',
      );
      expect(books['Rev']!.last.chapter, 22);
      expect(books['Rev']!.last.verse, 21);
    },
  );
}
