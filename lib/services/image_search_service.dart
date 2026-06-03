import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/image_search_result.dart';
import '../models/language.dart';
import '../models/reader_selection.dart';

abstract class ImageSearchService {
  Future<List<ImageSearchResult>> search({required ReaderSelection selection});
}

class WikimediaImageSearchService implements ImageSearchService {
  final Map<String, List<ImageSearchResult>> _cache = {};

  @visibleForTesting
  List<String> buildQueriesForTesting(ReaderSelection selection) {
    return _buildQueries(selection);
  }

  @override
  Future<List<ImageSearchResult>> search({
    required ReaderSelection selection,
  }) async {
    final queries = _buildQueries(selection);
    if (queries.isEmpty) return const [];

    final key = '${selection.language.name}|${queries.join('|')}'.toLowerCase();
    final cached = _cache[key];
    if (cached != null) return cached;

    final results = <ImageSearchResult>[];
    final seen = <String>{};
    for (final query in queries) {
      final queryResults = await _searchCommons(query);
      for (final result in queryResults) {
        if (seen.add(result.sourceUrl)) results.add(result);
        if (results.length >= 12) break;
      }
      if (results.length >= 8) break;
    }

    _cache[key] = results;
    return results;
  }

  Future<List<ImageSearchResult>> _searchCommons(String query) async {
    final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrsearch': query,
      'gsrnamespace': '6',
      'gsrlimit': '12',
      'prop': 'imageinfo',
      'iiprop': 'url',
      'iiurlwidth': '400',
      'format': 'json',
      'origin': '*',
    });
    final response = await http.get(uri);
    if (response.statusCode != 200) {
      throw Exception('Image search failed (${response.statusCode})');
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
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

    return results;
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

    for (final gloss in selection.glosses) {
      add(_englishGlossForSearch(gloss));
      if (queries.length >= 3) break;
    }

    final selectedText = selection.selectedText.trim();
    final selectedTextIsAscii = RegExp(
      r'^[A-Za-z0-9\s-]+$',
    ).hasMatch(selectedText);
    if (selection.language == TargetLanguage.latin || selectedTextIsAscii) {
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
        .replaceAll(
          RegExp(r'\b(fig|figurative|abbr|archaic|variant)\b\.?'),
          ' ',
        )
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
        .where((token) => token.isNotEmpty && !stopwords.contains(token))
        .take(3)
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
      'blood',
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
      'world',
    };
    if (tokens.any(noisyCommonsTerms.contains) && tokens.length <= 2) {
      return false;
    }

    return true;
  }
}

final imageSearchService = WikimediaImageSearchService();
