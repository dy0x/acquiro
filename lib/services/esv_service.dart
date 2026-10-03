import 'dart:collection';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../data/preferences.dart';
import '../models/book.dart';
import '../models/verse.dart';

class EsvChapterRequest {
  final String bookAbbr;
  final int chapter;

  const EsvChapterRequest({required this.bookAbbr, required this.chapter});

  @override
  bool operator ==(Object other) {
    return other is EsvChapterRequest &&
        other.bookAbbr == bookAbbr &&
        other.chapter == chapter;
  }

  @override
  int get hashCode => Object.hash(bookAbbr, chapter);
}

class EsvService {
  EsvService({required String apiKey}) : _apiKey = apiKey.trim();

  static const _host = 'api.esv.org';
  static const _chapterCacheLimit = 450;

  final String _apiKey;
  final LinkedHashMap<String, List<Verse>> _chapterCache = LinkedHashMap();

  int get _cachedVerseCount =>
      _chapterCache.values.fold(0, (total, verses) => total + verses.length);

  bool get isConfigured => _apiKey.isNotEmpty;

  Future<List<Verse>> fetchChapter({
    required String bookAbbr,
    required int chapter,
  }) async {
    _ensureConfigured();
    final cacheKey = '$bookAbbr.$chapter';
    final cached = _chapterCache.remove(cacheKey);
    if (cached != null) {
      _chapterCache[cacheKey] = cached;
      return cached;
    }

    final meta = bookMetaForAbbr(bookAbbr);
    final uri = Uri.https(_host, '/v3/passage/text/', {
      'q': '${meta.en} $chapter',
      'include-passage-references': 'false',
      'include-verse-numbers': 'true',
      'include-first-verse-numbers': 'true',
      'include-footnotes': 'false',
      'include-footnote-body': 'false',
      'include-headings': 'false',
      'include-short-copyright': 'false',
      'include-copyright': 'false',
    });
    final body = await _getJson(uri);
    final passages = body['passages'];
    if (passages is! List || passages.isEmpty) return const <Verse>[];

    final verses = _parseChapterText(
      bookAbbr: bookAbbr,
      chapter: chapter,
      raw: passages.first as String? ?? '',
    );
    _chapterCache[cacheKey] = verses;
    _trimChapterCache();
    return verses;
  }

  Future<List<Verse>> search(String query) async {
    _ensureConfigured();
    final uri = Uri.https(_host, '/v3/passage/search/', {
      'q': query,
      'page-size': '100',
      'page': '1',
    });
    final body = await _getJson(uri);
    final results = body['results'];
    if (results is! List) return const <Verse>[];

    return results
        .whereType<Map<String, dynamic>>()
        .map(_searchResultToVerse)
        .whereType<Verse>()
        .toList();
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await http.get(
      uri,
      headers: {'Authorization': 'Token $_apiKey'},
    );
    if (response.statusCode != 200) {
      throw Exception('ESV request failed (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Unexpected ESV response');
    }
    return decoded;
  }

  List<Verse> _parseChapterText({
    required String bookAbbr,
    required int chapter,
    required String raw,
  }) {
    final verses = <Verse>[];
    final linePattern = RegExp(r'^\s*\[(\d+)\]\s*(.*)$');
    int? currentVerse;
    final buffer = StringBuffer();

    void flush() {
      if (currentVerse == null) return;
      final text = buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isNotEmpty) {
        verses.add(
          Verse(
            bookAbbr: bookAbbr,
            chapter: chapter,
            verse: currentVerse,
            rawText: text,
            text: text,
          ),
        );
      }
      buffer.clear();
    }

    for (final line in raw.split('\n')) {
      final trimmed = line.trimRight();
      if (trimmed.isEmpty) continue;
      final match = linePattern.firstMatch(trimmed);
      if (match != null) {
        flush();
        currentVerse = int.tryParse(match.group(1)!);
        final initialText = (match.group(2) ?? '').trim();
        if (initialText.isNotEmpty) {
          buffer.write(initialText);
        }
        continue;
      }
      if (currentVerse != null) {
        if (buffer.isNotEmpty) buffer.write(' ');
        buffer.write(trimmed.trim());
      }
    }

    flush();
    return verses;
  }

  Verse? _searchResultToVerse(Map<String, dynamic> item) {
    final reference = item['reference'] as String?;
    final content = item['content'] as String?;
    if (reference == null || content == null) return null;

    final match = RegExp(r'^(.*?)\s+(\d+):(\d+)$').firstMatch(reference.trim());
    if (match == null) return null;

    final bookName = match.group(1)!.trim();
    final chapter = int.tryParse(match.group(2)!);
    final verseNum = int.tryParse(match.group(3)!);
    final meta = _metaByEnglishName(bookName);
    if (meta == null || chapter == null || verseNum == null) return null;

    final text = content.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) return null;

    return Verse(
      bookAbbr: meta.abbr,
      chapter: chapter,
      verse: verseNum,
      rawText: text,
      text: text,
    );
  }

  BookMeta? _metaByEnglishName(String name) {
    for (final meta in kBookMetadata) {
      if (meta.en == name) return meta;
    }
    return null;
  }

  void _trimChapterCache() {
    while (_cachedVerseCount > _chapterCacheLimit && _chapterCache.isNotEmpty) {
      _chapterCache.remove(_chapterCache.keys.first);
    }
  }

  void _ensureConfigured() {
    if (!isConfigured) {
      throw Exception('Add an ESV API key to use the ESV.');
    }
  }
}

final esvServiceProvider = Provider<EsvService>((ref) {
  return EsvService(apiKey: ref.watch(esvApiKeyProvider));
});

final esvChapterProvider =
    FutureProvider.family<List<Verse>, EsvChapterRequest>((ref, request) {
      return ref
          .watch(esvServiceProvider)
          .fetchChapter(bookAbbr: request.bookAbbr, chapter: request.chapter);
    });
