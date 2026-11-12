import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/image_search_result.dart';
import '../models/language.dart';
import '../models/reader_selection.dart';

abstract class ImageSearchService {
  Future<List<ImageSearchResult>> search({
    required ReaderSelection selection,
    String? query,
  });
}

class WikimediaImageSearchService implements ImageSearchService {
  final Map<String, List<ImageSearchResult>> _cache = {};
  final http.Client _client;

  WikimediaImageSearchService({http.Client? client})
    : _client = client ?? http.Client();

  List<String> buildQueries(ReaderSelection selection) {
    return _buildQueries(selection);
  }

  @override
  Future<List<ImageSearchResult>> search({
    required ReaderSelection selection,
    String? query,
  }) async {
    final queries = query == null ? _buildQueries(selection) : [query.trim()];
    if (queries.firstOrNull == '') return const [];
    if (queries.isEmpty) return const [];

    final key = '${selection.language.name}|${queries.join('|')}'.toLowerCase();
    final cached = _cache[key];
    if (cached != null) return cached;

    final results = <ImageSearchResult>[];
    final seen = <String>{};
    Object? lastError;
    var succeeded = false;
    for (final query in queries.take(1)) {
      for (final search in [_searchWikipedia, _searchCommons]) {
        try {
          final queryResults = await search(query);
          succeeded = true;
          for (final result in queryResults) {
            if (seen.add(result.imageUrl)) results.add(result);
          }
        } catch (error) {
          lastError = error;
        }
      }
    }
    if (!succeeded && lastError != null) throw lastError;
    final limited = results.take(8).toList();

    _cache[key] = limited;
    return limited;
  }

  Future<List<ImageSearchResult>> _searchWikipedia(String query) async {
    final uri = Uri.https('en.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'titles': query,
      'redirects': '1',
      'prop': 'pageimages|pageprops',
      'piprop': 'thumbnail|original|name',
      'pithumbsize': '600',
      'pilicense': 'free',
      'ppprop': 'disambiguation',
      'format': 'json',
      'formatversion': '2',
    });
    final body = await _getJson(uri);
    final pages = (body['query'] as Map<String, dynamic>?)?['pages'];
    if (pages is! List) return const [];
    final results = <ImageSearchResult>[];
    for (final page in pages.whereType<Map<String, dynamic>>()) {
      if (page.containsKey('missing') ||
          (page['pageprops'] as Map?)?.containsKey('disambiguation') == true) {
        continue;
      }
      final thumbnail = (page['thumbnail'] as Map?)?['source'];
      final original = (page['original'] as Map?)?['source'];
      final title = page['title'] as String?;
      final imageName = page['pageimage'] as String?;
      if (thumbnail is! String ||
          original is! String ||
          title == null ||
          imageName == null) {
        continue;
      }
      results.add(
        ImageSearchResult(
          title: title,
          thumbnailUrl: thumbnail,
          imageUrl: original,
          sourceUrl: Uri.https(
            'en.wikipedia.org',
            '/wiki/File:${imageName.replaceAll(' ', '_')}',
          ).toString(),
        ),
      );
    }
    return results;
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _client
        .get(
          uri,
          headers: {
            'User-Agent': 'Acquiro/1.0 (https://github.com/dy0x/Acquiro)',
          },
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('Image search failed (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (body.containsKey('error')) throw Exception('Image search unavailable');
    return body;
  }

  Future<List<ImageSearchResult>> _searchCommons(String query) async {
    final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrsearch': '"$query" filetype:bitmap',
      'gsrnamespace': '6',
      'gsrlimit': '12',
      'prop': 'imageinfo',
      'iiprop': 'url',
      'iiurlwidth': '400',
      'format': 'json',
      'origin': '*',
    });
    final body = await _getJson(uri);
    final queryData = body['query'] as Map<String, dynamic>?;
    final pages = queryData?['pages'] as Map<String, dynamic>?;
    final results = <ImageSearchResult>[];
    if (pages != null) {
      final entries = pages.values.whereType<Map<String, dynamic>>().toList()
        ..sort(
          (a, b) =>
              (a['index'] as int? ?? 0).compareTo(b['index'] as int? ?? 0),
        );
      for (final page in entries) {
        final imageInfo = page['imageinfo'];
        if (imageInfo is! List || imageInfo.isEmpty) continue;
        final info = imageInfo.first;
        if (info is! Map<String, dynamic>) continue;
        final thumb = info['thumburl'] as String?;
        final url = info['url'] as String?;
        final source = info['descriptionurl'] as String?;
        if (thumb == null || url == null || source == null) continue;
        final title = (page['title'] as String? ?? '').replaceFirst(
          'File:',
          '',
        );
        if (!_matchesTopic(title, query)) continue;
        results.add(
          ImageSearchResult(
            title: (page['title'] as String? ?? 'Image').replaceFirst(
              'File:',
              '',
            ),
            thumbnailUrl: thumb,
            imageUrl: url,
            sourceUrl: source,
          ),
        );
      }
    }

    results.sort(
      (a, b) =>
          _topicScore(b.title, query).compareTo(_topicScore(a.title, query)),
    );
    return results;
  }

  int _topicScore(String title, String query) {
    final normalized = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    final phrase = query.toLowerCase();
    return (normalized.startsWith('$phrase ') ? 100 : 0) +
        (normalized.contains(phrase) ? 50 : 0) -
        normalized.split(' ').length;
  }

  bool _matchesTopic(String title, String query) {
    if (RegExp(r'[^\x00-\x7F]').hasMatch(query)) {
      return title.toLowerCase().contains(query.toLowerCase());
    }
    final words = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .split(' ');
    final tokens = query.toLowerCase().split(' ');
    return tokens.every(
      (token) => words.contains(token) || words.contains('${token}s'),
    );
  }

  List<String> _buildQueries(ReaderSelection selection) {
    final queries = <String>[];
    final seen = <String>{};

    void add(String value) {
      final normalized = value.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (normalized.length < 2) return;
      if (!_isVisualQuery(normalized)) return;
      if (seen.add(normalized.toLowerCase())) queries.add(normalized);
    }

    if (selection.language == TargetLanguage.chineseCUV) {
      if (selection.selectedText == '神') return ['God in Christianity'];
      if (selection.selectedText == '水' &&
          selection.glosses.any(
            (gloss) => gloss.trim().toLowerCase() == 'water',
          )) {
        return ['water drop'];
      }
      if ((selection.selectedText == '分开' || selection.selectedText == '分開') &&
          selection.hasBibleReference &&
          selection.bookAbbr == 'Gen' &&
          selection.chapter == 1 &&
          selection.verse == 4) {
        return ['Separation of Light from Darkness'];
      }
    }

    const biblicalTerms = {
      '葡萄树': 'grapevine',
      '葡萄樹': 'grapevine',
      '约柜': 'Ark of the Covenant',
      '約櫃': 'Ark of the Covenant',
      '芥菜种': 'mustard seed',
      '芥菜種': 'mustard seed',
    };
    final biblicalTerm = biblicalTerms[selection.selectedText.trim()];
    if (biblicalTerm != null) return [biblicalTerm];

    for (final gloss in selection.glosses) {
      add(_englishGlossForSearch(gloss));
      if (queries.length >= 3) break;
    }

    final selectedText = selection.selectedText.trim();
    final selectedTextIsAscii = RegExp(
      r'^[A-Za-z0-9\s-]+$',
    ).hasMatch(selectedText);
    if (queries.isEmpty &&
        selectedTextIsAscii &&
        selection.language != TargetLanguage.latin) {
      add(selectedText);
    }

    return queries.take(4).toList();
  }

  String _englishGlossForSearch(String gloss) {
    var value = gloss.toLowerCase();
    final separators = ['/', ';', ',', ':'];
    for (final separator in separators) {
      final index = value.indexOf(separator);
      if (index != -1) value = value.substring(0, index);
    }
    value = value
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'\b(figurative|abbr|archaic|variant)\b\.?'), ' ')
        .replaceAll(RegExp(r'\b(to be|to|be|being|there is)\b'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final stopwords = {
      'the',
      'a',
      'an',
      'of',
      'in',
      'on',
      'for',
      'with',
      'and',
      'or',
      'as',
      'from',
      'by',
      'at',
      'into',
      'that',
      'this',
      'it',
      'he',
      'she',
      'they',
      'his',
      'her',
      'its',
      'not',
      'also',
      'etc',
    };
    final tokens = value
        .split(' ')
        .skipWhile((token) => stopwords.contains(token))
        .where((token) => token.isNotEmpty)
        .take(8)
        .toList();
    if (tokens.isEmpty) return '';
    return tokens.join(' ');
  }

  bool _isVisualQuery(String query) {
    final value = query.toLowerCase();
    final tokens = value.split(RegExp(r'\s+')).where((token) {
      return token.isNotEmpty;
    }).toList();
    if (tokens.isEmpty) return false;

    const abstractTerms = {
      'righteousness',
      'grace',
      'spirit',
      'about',
      'again',
      'all',
      'already',
      'also',
      'although',
      'any',
      'be',
      'because',
      'become',
      'being',
      'can',
      'could',
      'exist',
      'exists',
      'first',
      'have',
      'has',
      'having',
      'if',
      'may',
      'more',
      'most',
      'much',
      'must',
      'not',
      'now',
      'only',
      'other',
      'own',
      'same',
      'shall',
      'some',
      'there',
      'therefore',
      'thing',
      'things',
      'to',
      'very',
      'was',
      'were',
      'will',
      'would',
      'yet',
    };
    if (tokens.every(abstractTerms.contains)) return false;

    const noisyCommonsTerms = {
      'aid',
      'chart',
      'condom',
      'data',
      'diagram',
      'donation',
      'donations',
      'graph',
      'map',
      'rate',
      'statistics',
      'use',
      'usage',
    };
    if (tokens.any(noisyCommonsTerms.contains) && tokens.length <= 2) {
      return false;
    }

    return true;
  }
}

final imageSearchService = WikimediaImageSearchService();
