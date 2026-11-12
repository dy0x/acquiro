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

  test('keeps dictionary suggestions available for manual searches', () {
    final service = WikimediaImageSearchService();
    expect(
      service.buildQueries(
        selection(selectedText: '义', glosses: ['righteousness']),
      ),
      ['righteousness'],
    );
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

  test('keeps dictionary senses available without passage-specific rules', () {
    final service = WikimediaImageSearchService();
    expect(
      service.buildQueries(selection(selectedText: '无花果', glosses: ['fig'])),
      ['fig'],
    );
    final word = selection(
      selectedText: '分开',
      glosses: ['to separate', 'to part'],
    );
    expect(service.buildQueries(word.copyWith(chapter: 1, verse: 4)), [
      'separate',
      'part',
    ]);
  });

  Map<String, dynamic> commonsPage(
    String title, {
    String description = '',
    int index = 1,
  }) => {
    'index': index,
    'title': 'File:$title',
    'imageinfo': [
      {
        'thumburl': 'https://example.org/$index-thumb.jpg',
        'url': 'https://example.org/$index.jpg',
        'descriptionurl': 'https://example.org/$index',
        'extmetadata': {
          'ImageDescription': {'value': description},
        },
      },
    ],
  };

  test(
    'planned descriptions use keywords and relevant provider metadata',
    () async {
      final commonsQueries = <String>[];
      final service = WikimediaImageSearchService(
        client: MockClient((request) async {
          if (request.url.host == 'en.wikipedia.org') {
            return http.Response('{"query":{"pages":[]}}', 200);
          }
          commonsQueries.add(request.url.queryParameters['gsrsearch']!);
          return http.Response(
            jsonEncode({
              'query': {
                'pages': {
                  '1': commonsPage('Sunlit garden sculpture.jpg', index: 1),
                  '2': commonsPage('Forest path.jpg', index: 2),
                  '3': commonsPage(
                    'DSC123.jpg',
                    description: '<p>A path through the garden.</p>',
                    index: 3,
                  ),
                  '4': commonsPage('Sunlit garden path.jpg', index: 4),
                  '5': commonsPage(
                    'Pathology.jpg',
                    description: 'Sunlit garden',
                    index: 5,
                  ),
                },
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final word = selection(selectedText: '园', glosses: ['garden']);
      final results = await service.search(
        selection: word,
        plannedQuery: 'sunlit garden path',
      );
      expect(commonsQueries, ['sunlit garden path filetype:bitmap']);
      expect(results.map((result) => result.title), [
        'Sunlit garden path.jpg',
        'DSC123.jpg',
      ]);
      // The same text in manual mode must not reuse the relaxed cached results.
      final manual = await service.search(
        selection: word,
        query: 'sunlit garden path',
        plannedQuery: 'ignored plan',
      );
      expect(commonsQueries.last, '"sunlit garden path" filetype:bitmap');
      expect(manual.map((result) => result.title), ['Sunlit garden path.jpg']);
    },
  );

  test(
    'manual matching normalizes hyphens and straight or curly apostrophes',
    () async {
      for (final query in [
        "shepherd's well-lit garden",
        'shepherd’s well-lit garden',
      ]) {
        final service = WikimediaImageSearchService(
          client: MockClient((request) async {
            if (request.url.host == 'en.wikipedia.org') {
              return http.Response('{"query":{"pages":[]}}', 200);
            }
            expect(
              request.url.queryParameters['gsrsearch'],
              '"$query" filetype:bitmap',
            );
            return http.Response(
              jsonEncode({
                'query': {
                  'pages': {
                    '1': commonsPage('Shepherd\u2019s well lit garden.jpg'),
                    '2': commonsPage('Shepherds garden.jpg', index: 2),
                  },
                },
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        );
        final results = await service.search(
          selection: selection(selectedText: '园', glosses: ['garden']),
          query: query,
        );
        expect(results.map((result) => result.title), [
          'Shepherd’s well lit garden.jpg',
        ]);
      }
    },
  );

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
              headers: {'content-type': 'application/json; charset=utf-8'},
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
            headers: {'content-type': 'application/json; charset=utf-8'},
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
