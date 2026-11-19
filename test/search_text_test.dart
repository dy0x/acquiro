import 'package:acquiro/data/bible_repository.dart';
import 'package:acquiro/widgets/search_match_scope.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a typed straight apostrophe finds curly ones in the KJV', () async {
    final bible = await BibleRepository.load(
      languages: {BibleLanguage.englishKjv},
    );
    final results = bible.search("Jacob's thigh", BibleLanguage.englishKjv);
    expect(
      results.map(
        (verse) => '${verse.bookAbbr} ${verse.chapter}:${verse.verse}',
      ),
      containsAll(['Gen 32:25', 'Gen 32:32']),
    );
    expect(bible.search("'", BibleLanguage.englishKjv), isNotEmpty);
  });

  test('highlights cover the curly text a straight query matched', () {
    const text = 'the hollow of Jacob’s thigh, “saying”';
    final ranges = searchMatchRanges(text, "jacob's");
    expect(ranges, hasLength(1));
    expect(ranges.single.textInside(text), 'Jacob’s');
    expect(
      searchMatchRanges(text, '"saying"').single.textInside(text),
      '“saying”',
    );
  });
}
