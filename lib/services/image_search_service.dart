import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/image_search_result.dart';
import '../models/language.dart';
import '../models/reader_selection.dart';

abstract class ImageSearchService {
  Future<List<ImageSearchResult>> search({
    required ReaderSelection selection,
  });
}

class WikimediaImageSearchService implements ImageSearchService {
  final Map<String, List<ImageSearchResult>> _cache = {};

  @override
  Future<List<ImageSearchResult>> search({
    required ReaderSelection selection,
  }) async {
    final query = _buildQuery(selection);
    final key = '${selection.language.name}|$query'.toLowerCase();
    final cached = _cache[key];
    if (cached != null) return cached;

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
        ..sort((a, b) => (a['index'] as int? ?? 0).compareTo(b['index'] as int? ?? 0));
      for (final page in entries) {
        final imageInfo = page['imageinfo'];
        if (imageInfo is! List || imageInfo.isEmpty) continue;
        final info = imageInfo.first;
        if (info is! Map<String, dynamic>) continue;
        final thumb = info['thumburl'] as String?;
        final url = info['url'] as String?;
        final source = info['descriptionurl'] as String?;
        if (thumb == null || url == null || source == null) continue;
        results.add(ImageSearchResult(
          title: (page['title'] as String? ?? 'Image').replaceFirst('File:', ''),
          thumbnailUrl: thumb,
          imageUrl: url,
          sourceUrl: source,
        ));
      }
    }

    _cache[key] = results;
    return results;
  }

  String _buildQuery(ReaderSelection selection) {
    if (selection.language == TargetLanguage.latin) {
      final gloss = selection.glosses.isEmpty ? '' : selection.glosses.first;
      final glossQuery = _englishGlossForSearch(gloss);
      if (glossQuery.isNotEmpty) return glossQuery;
    }
    return selection.selectedText;
  }

  String _englishGlossForSearch(String gloss) {
    var value = gloss;
    final slash = value.indexOf('/');
    if (slash != -1) value = value.substring(0, slash);
    final semicolon = value.indexOf(';');
    if (semicolon != -1) value = value.substring(0, semicolon);
    value = value
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'[^A-Za-z0-9\s-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final stopwords = {
      'to',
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
    };
    final tokens = value
        .split(' ')
        .where((token) => token.isNotEmpty && !stopwords.contains(token.toLowerCase()))
        .take(3)
        .toList();
    return tokens.join(' ');
  }
}

final imageSearchService = WikimediaImageSearchService();
