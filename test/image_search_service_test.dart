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

    final queries = service.buildQueries(
      selection(
        selectedText: '有',
        glosses: const ['to have; there is; to exist; to be'],
      ),
    );

    expect(queries, isEmpty);
  });

  test('keeps concrete glosses for image search', () {
    final service = WikimediaImageSearchService();

    final queries = service.buildQueries(
      selection(selectedText: '羊', glosses: const ['sheep; goat']),
    );

    expect(queries, contains('sheep'));
  });

  test('searches blood without falling back to the Chinese character', () {
    final service = WikimediaImageSearchService();

    final queries = service.buildQueries(
      selection(selectedText: '血', glosses: const ['blood']),
    );

    expect(queries, ['blood']);
  });
  test('uses English gloss instead of ambiguous Latin spelling', () {
    expect(
      WikimediaImageSearchService().buildQueries(
        selection(
          selectedText: 'canis',
          glosses: ['dog'],
          language: TargetLanguage.latin,
        ),
      ),
      ['dog'],
    );
  });

  test('preserves fig and chooses specific biblical image queries', () {
    final service = WikimediaImageSearchService();
    expect(
      service.buildQueries(selection(selectedText: '无花果', glosses: ['fig'])),
      ['fig'],
    );
    expect(
      service.buildQueries(selection(selectedText: '葡萄树', glosses: ['vine'])),
      ['grapevine'],
    );
    expect(
      service.buildQueries(selection(selectedText: '约柜', glosses: ['ark'])),
      ['Ark of the Covenant'],
    );
    expect(
      service.buildQueries(
        selection(selectedText: '义', glosses: ['righteousness']),
      ),
      isEmpty,
    );
  });

  test('searches for the Christian God for 神', () {
    final service = WikimediaImageSearchService();
    expect(
      service.buildQueries(selection(selectedText: '神', glosses: ['God'])),
      ['God in Christianity'],
    );
    expect(
      service.buildQueries(
        selection(selectedText: '神', glosses: ['god; deity']),
      ),
      ['God in Christianity'],
    );
  });

  test('uses the Genesis context for separating light and dark', () {
    final service = WikimediaImageSearchService();
    final word = selection(
      selectedText: '分开',
      glosses: ['to separate', 'to part'],
    );
    expect(service.buildQueries(word.copyWith(chapter: 1, verse: 4)), [
      'Separation of Light from Darkness',
    ]);
    expect(service.buildQueries(word), ['separate', 'part']);
  });

  test('searches for a visible water drop instead of a molecule', () {
    final service = WikimediaImageSearchService();
    expect(
      service.buildQueries(selection(selectedText: '水', glosses: ['water'])),
      ['water drop'],
    );
  });

  test('searches the explicitly edited query', () async {
    final requests = <Uri>[];
    final service = WikimediaImageSearchService(
      client: MockClient((request) async {
        requests.add(request.url);
        return http.Response(
          request.url.host == 'en.wikipedia.org'
              ? '{"query":{"pages":[]}}'
              : '{"query":{"pages":{}}}',
          200,
        );
      }),
    );
    await service.search(
      selection: selection(selectedText: '羊', glosses: ['sheep']),
      query: 'lamb',
    );
    expect(requests.first.queryParameters['titles'], 'lamb');
    expect(
      requests.last.queryParameters['gsrsearch'],
      '"lamb" filetype:bitmap',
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
                      'pageimage': 'Sheep.jpg',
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
