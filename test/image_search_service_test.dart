import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:acquiro/services/image_search_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ReaderSelection selection({
    required String selectedText,
    required List<String> glosses,
    TargetLanguage language = TargetLanguage.chineseCUV,
  }) {
    return ReaderSelection(
      entry: DictionaryEntry(term: selectedText, reading: '', glosses: glosses),
      selectedText: selectedText,
      verseContext: '',
      bookAbbr: 'Gen',
      chapter: 1,
      verse: 1,
      language: language,
      anchorPosition: Offset.zero,
    );
  }

  test('skips abstract Chinese function words for image search', () {
    final service = WikimediaImageSearchService();

    final queries = service.buildQueriesForTesting(
      selection(
        selectedText: '有',
        glosses: const ['to have; there is; to exist; to be'],
      ),
    );

    expect(queries, isEmpty);
  });

  test('keeps concrete glosses for image search', () {
    final service = WikimediaImageSearchService();

    final queries = service.buildQueriesForTesting(
      selection(selectedText: '羊', glosses: const ['sheep; goat']),
    );

    expect(queries, contains('sheep'));
  });

  test('does not use single Chinese characters as fallback image queries', () {
    final service = WikimediaImageSearchService();

    final queries = service.buildQueriesForTesting(
      selection(selectedText: '血', glosses: const ['blood']),
    );

    expect(queries, isEmpty);
  });
}
