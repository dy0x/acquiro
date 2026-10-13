import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

  test('searches blood without falling back to the Chinese character', () {
    final service = WikimediaImageSearchService();

    final queries = service.buildQueriesForTesting(
      selection(selectedText: '血', glosses: const ['blood']),
    );

    expect(queries, ['blood']);
  });
  test('uses English gloss instead of ambiguous Latin spelling', () {
    expect(
      WikimediaImageSearchService().buildQueriesForTesting(
        selection(
          selectedText: 'canis',
          glosses: ['dog'],
          language: TargetLanguage.latin,
        ),
      ),
      ['dog'],
    );
  });

  test(
    'prefers the topic image and rejects incidental Commons matches',
    () async {
      final service = WikimediaImageSearchService(
        client: MockClient((request) async {
          if (request.url.host == 'en.wikipedia.org') {
            return http.Response(
              jsonEncode({
                'query': {
                  'pages': [
                    {
                      'title': 'Sheep',
                      'thumbnail': {
                        'source': 'https://example.org/sheep-thumb.jpg',
                      },
                      'original': {'source': 'https://example.org/sheep.jpg'},
                    },
                  ],
                },
              }),
              200,
            );
          }
          expect(
            request.url.queryParameters['gsrsearch'],
            '"sheep" filetype:bitmap',
          );
          return http.Response(
            jsonEncode({
              'query': {
                'pages': {
                  '1': {
                    'index': 1,
                    'title': 'File:Village festival.jpg',
                    'imageinfo': [
                      {
                        'thumburl': 'https://example.org/festival-thumb.jpg',
                        'url': 'https://example.org/festival.jpg',
                        'descriptionurl': 'https://example.org/festival',
                      },
                    ],
                  },
                  '2': {
                    'index': 2,
                    'title': 'File:Sheep grazing.jpg',
                    'imageinfo': [
                      {
                        'thumburl': 'https://example.org/grazing-thumb.jpg',
                        'url': 'https://example.org/grazing.jpg',
                        'descriptionurl': 'https://example.org/grazing',
                      },
                    ],
                  },
                },
              },
            }),
            200,
          );
        }),
      );
      final results = await service.search(
        selection: selection(selectedText: '羊', glosses: ['sheep']),
      );
      expect(results.map((result) => result.title), [
        'Sheep',
        'Sheep grazing.jpg',
      ]);
    },
  );

  test(
    'falls back when Wikipedia fails and skips disambiguation images',
    () async {
      for (final fail in [true, false]) {
        final service = WikimediaImageSearchService(
          client: MockClient((request) async {
            if (request.url.host == 'en.wikipedia.org') {
              return fail
                  ? http.Response('', 503)
                  : http.Response(
                      jsonEncode({
                        'query': {
                          'pages': [
                            {
                              'title': 'Sheep',
                              'pageprops': {'disambiguation': ''},
                              'thumbnail': {
                                'source': 'https://example.org/wrong.jpg',
                              },
                              'original': {
                                'source': 'https://example.org/wrong.jpg',
                              },
                            },
                          ],
                        },
                      }),
                      200,
                    );
            }
            return http.Response('{"query":{"pages":{}}}', 200);
          }),
        );
        expect(
          await service.search(
            selection: selection(selectedText: '羊', glosses: ['sheep']),
          ),
          isEmpty,
        );
      }
    },
  );
}
