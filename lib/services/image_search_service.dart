import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/image_search_result.dart';
import '../models/language.dart';
import '../models/reader_selection.dart';

abstract class ImageSearchService {
  /// [plannedQuery] accepts an AI-generated visual description and enables
  /// keyword retrieval. A manual [query] takes precedence and uses strict search.
  Future<List<ImageSearchResult>> search({
    required ReaderSelection selection,
    String? query,
    String? plannedQuery,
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
    String? plannedQuery,
  }) async {
    // Explicit edits take precedence and retain strict phrase search behavior.
    final planned = query == null && plannedQuery != null;
    final suppliedQuery = query ?? plannedQuery;
    final queries = suppliedQuery == null
        ? _buildQueries(selection)
        : [suppliedQuery.trim()];
    if (queries.firstOrNull == '') return const [];
    if (queries.isEmpty) return const [];

    final key = '${selection.language.name}|$planned|${queries.join('|')}'
        .toLowerCase();
    final cached = _cache[key];
    if (cached != null) return cached;

    try {
      final bing = await _searchBing(queries.first);
      if (bing.isNotEmpty) {
        _cache[key] = bing;
        return bing;
      }
    } catch (_) {
      // The public endpoint can change or challenge clients. Use Wikimedia.
    }

    final results = <ImageSearchResult>[];
    final seen = <String>{};
    Object? lastError;
    var succeeded = false;
    for (final query in queries.take(1)) {
      for (final search in [
        _searchWikipedia,
        (String value) => _searchCommons(value, planned: planned),
      ]) {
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

  Future<List<ImageSearchResult>> _searchBing(String query) async {
    final uri = Uri.https('www.bing.com', '/images/async', {
      'q': query,
      'mmasync': '1',
      'count': '35',
      'first': '1',
      'adlt': 'strict',
    });
    // Do not follow redirects into consent or challenge flows.
    final request = http.Request('GET', uri)..followRedirects = false;
    request.headers['User-Agent'] =
        'Acquiro/1.0 (https://github.com/dy0x/Acquiro)';
    final response = await (() async => http.Response.fromStream(
      await _client.send(request),
    ))().timeout(const Duration(seconds: 10));
    if (response.statusCode != 200 || response.body.length > 2 * 1024 * 1024) {
      return const [];
    }
    final html = response.body;
    if (RegExp(
      r'(captcha|/challenge|verify you are human)',
      caseSensitive: false,
    ).hasMatch(html)) {
      return const [];
    }

    final results = <ImageSearchResult>[];
    final seen = <String>{};
    // Extract only quoted anchor attributes; never interpret scripts or markup.
    final anchors = RegExp(
      r'''<a\b(?:[^'">]|"[^"]*"|'[^']*')*>''',
      caseSensitive: false,
    );
    final attributes = RegExp(
      r'''([^\s=<>/]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''',
    );
    for (final anchor in anchors.allMatches(html)) {
      final values = <String, String>{};
      for (final attribute in attributes.allMatches(anchor.group(0)!)) {
        values[attribute.group(1)!.toLowerCase()] = _decodeHtmlAttribute(
          attribute.group(2) ?? attribute.group(3)!,
        );
      }
      if (!(values['class'] ?? '').split(RegExp(r'\s+')).contains('iusc')) {
        continue;
      }
      try {
        final metadata = jsonDecode(values['m'] ?? '');
        if (metadata is! Map<String, dynamic>) continue;
        final original = _webUrl(metadata['murl']);
        final thumbnail = _webUrl(metadata['turl']);
        final source = _webUrl(metadata['purl']);
        if (original == null || thumbnail == null || source == null) continue;
        if (!seen.add(original)) continue;
        final title = metadata['t'] is String
            ? metadata['t']
            : metadata['desc'];
        results.add(
          ImageSearchResult(
            title: title is String && title.trim().isNotEmpty ? title : 'Image',
            thumbnailUrl: thumbnail,
            imageUrl: original,
            sourceUrl: source,
          ),
        );
        if (results.length == 8) break;
      } on FormatException {
        // A malformed result must not hide other valid results.
      }
    }
    return results;
  }

  String? _webUrl(Object? value) {
    if (value is! String || RegExp(r'[\x00-\x20\x7f\\]').hasMatch(value)) {
      return null;
    }
    final uri = Uri.tryParse(value);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri.toString();
  }

  String _decodeHtmlAttribute(String value) => value.replaceAllMapped(
    RegExp(r'&(?:quot|apos|amp|lt|gt|#\d+|#x[0-9a-fA-F]+);'),
    (match) {
      final entity = match.group(0)!;
      const named = {
        '&quot;': '"',
        '&apos;': "'",
        '&amp;': '&',
        '&lt;': '<',
        '&gt;': '>',
      };
      if (named.containsKey(entity)) return named[entity]!;
      final hex = entity.startsWith('&#x');
      final code = int.tryParse(
        entity.substring(hex ? 3 : 2, entity.length - 1),
        radix: hex ? 16 : 10,
      );
      if (code == null ||
          code <= 0 ||
          code > 0x10ffff ||
          (code >= 0xd800 && code <= 0xdfff)) {
        return entity;
      }
      return String.fromCharCode(code);
    },
  );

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

  Future<List<ImageSearchResult>> _searchCommons(
    String query, {
    bool planned = false,
  }) async {
    final keywords = _normalize(query);
    if (keywords.isEmpty) return const [];
    final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrsearch': planned
          ? '$keywords filetype:bitmap'
          : '"$query" filetype:bitmap',
      'gsrnamespace': '6',
      'gsrlimit': '12',
      'prop': 'imageinfo',
      'iiprop': planned ? 'url|extmetadata' : 'url',
      'iiurlwidth': '400',
      'format': 'json',
      'origin': '*',
    });
    final body = await _getJson(uri);
    final queryData = body['query'] as Map<String, dynamic>?;
    final pages = queryData?['pages'] as Map<String, dynamic>?;
    final results = <ImageSearchResult>[];
    final scores = <String, int>{};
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
        final metadata = info['extmetadata'];
        final description = metadata is Map
            ? ['ObjectName', 'ImageDescription']
                  .map((key) {
                    final field = metadata[key];
                    return field is Map ? field['value']?.toString() ?? '' : '';
                  })
                  .join(' ')
            : '';
        final evidence = planned ? '$title $description' : title;
        if (planned
            ? !_matchesPlannedTopic(evidence, query)
            : !_matchesTopic(title, query)) {
          continue;
        }
        scores[title] =
            _topicScore(title, query) +
            (planned ? _matchedTokens(evidence, query) * 100 : 0);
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
      (a, b) => (scores[b.title] ?? 0).compareTo(scores[a.title] ?? 0),
    );
    return results;
  }

  int _topicScore(String title, String query) {
    final normalized = _normalize(title);
    final phrase = _normalize(query);
    return (normalized.startsWith('$phrase ') ? 100 : 0) +
        (normalized.contains(phrase) ? 50 : 0) -
        normalized.split(' ').length;
  }

  String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'&(?:#\d+|#x[0-9a-f]+|[a-z]+);'), ' ')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();

  bool _containsToken(Set<String> words, String token) =>
      words.contains(token) || words.contains('${token}s');

  int _matchedTokens(String evidence, String query) {
    final words = _normalize(evidence).split(' ').toSet();
    return _normalize(
      query,
    ).split(' ').toSet().where((token) => _containsToken(words, token)).length;
  }

  bool _matchesTopic(String title, String query) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) return false;
    return _matchedTokens(title, query) == normalized.split(' ').toSet().length;
  }

  bool _matchesPlannedTopic(String evidence, String query) {
    final tokens = _normalize(query).split(' ').toSet();
    if (tokens.length <= 2) return _matchesTopic(evidence, query);
    final words = _normalize(evidence).split(' ').toSet();
    // Descriptive plans usually end in the subject. Keep that anchor and
    // require two thirds of the keywords, allowing a missing visual modifier.
    return _containsToken(words, tokens.last) &&
        _matchedTokens(evidence, query) * 3 >= tokens.length * 2;
  }

  List<String> _buildQueries(ReaderSelection selection) {
    final queries = <String>[];
    final seen = <String>{};

    void add(String value) {
      final normalized = value.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (normalized.length < 2) return;
      if (seen.add(normalized.toLowerCase())) queries.add(normalized);
    }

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
}

final imageSearchService = WikimediaImageSearchService();
