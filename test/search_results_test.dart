import 'package:acquiro/data/search_results.dart';
import 'package:acquiro/models/verse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Verse verse({
    required String bookAbbr,
    required int chapter,
    required int verse,
    required String text,
  }) {
    return Verse(
      bookAbbr: bookAbbr,
      chapter: chapter,
      verse: verse,
      rawText: text,
      text: text,
    );
  }

  test('groupSearchResults merges target and English matches by reference', () {
    final results = groupSearchResults(
      targetResults: [
        verse(bookAbbr: 'Gen', chapter: 1, verse: 1, text: '起初神创造天地'),
      ],
      englishResults: [
        verse(
          bookAbbr: 'Gen',
          chapter: 1,
          verse: 1,
          text: 'In the beginning God created the heaven and the earth.',
        ),
      ],
    );

    expect(results, hasLength(1));
    expect(results.first.targetVerse?.text, '起初神创造天地');
    expect(
      results.first.englishVerse?.text,
      'In the beginning God created the heaven and the earth.',
    );
  });

  test('groupSearchResults preserves English-only matches', () {
    final results = groupSearchResults(
      targetResults: const [],
      englishResults: [
        verse(
          bookAbbr: 'John',
          chapter: 3,
          verse: 16,
          text: 'For God so loved the world',
        ),
      ],
    );

    expect(results, hasLength(1));
    expect(results.first.targetVerse, isNull);
    expect(results.first.englishVerse?.verse, 16);
  });
}
