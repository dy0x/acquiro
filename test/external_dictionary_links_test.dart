import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:acquiro/services/external_dictionary_links.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ReaderSelection selectionFor(TargetLanguage language, String text) {
    return ReaderSelection(
      entry: DictionaryEntry(term: text, reading: '', glosses: const ['test']),
      selectedText: text,
      verseContext: 'verse',
      bookAbbr: 'Gen',
      chapter: 1,
      verse: 1,
      language: language,
      anchorPosition: Offset.zero,
    );
  }

  test('Pleco link uses app deep link with encoded query and fallback', () {
    final links = buildExternalDictionaryLinks(
      selectionFor(TargetLanguage.chineseCUV, '你好'),
    );

    final pleco = links.firstWhere((link) => link.label == 'Pleco');
    expect(
      pleco.uri.toString(),
      'plecoapi://x-callback-url/s?q=%E4%BD%A0%E5%A5%BD',
    );
    expect(pleco.fallbackUri, isNotNull);
    expect(pleco.subtitle, 'Open in Pleco');
  });

  test('Latin links remain plain web links', () {
    final links = buildExternalDictionaryLinks(
      selectionFor(TargetLanguage.latin, 'verbum'),
    );

    expect(links.every((link) => link.fallbackUri == null), isTrue);
    expect(links.first.uri.scheme, 'https');
  });
}
