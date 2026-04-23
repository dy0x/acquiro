import 'dart:convert';

import '../models/dictionary_entry.dart';

class DictionaryLoader {
  /// Builds a term→entry map from Yomitan term_bank JSON strings.
  /// Safe to run in a compute() isolate.
  static Map<String, DictionaryEntry> buildIndex(List<String> jsonStrings) {
    final map = <String, DictionaryEntry>{};

    for (final jsonStr in jsonStrings) {
      final List<dynamic> rows = jsonDecode(jsonStr) as List<dynamic>;
      for (final row in rows) {
        final term = row[0] as String;
        if (map.containsKey(term)) continue;

        final reading = row[1] as String;
        final glosses = _extractGlosses(row[5]);
        if (glosses.isEmpty) continue;

        map[term] = DictionaryEntry(term: term, reading: reading, glosses: glosses);
      }
    }

    return map;
  }

  static List<String> _extractGlosses(dynamic raw) {
    if (raw is! List) return [];

    for (final item in raw) {
      if (item is Map && item['type'] == 'structured-content') {
        final glosses = _findDefinitionList(item['content']);
        if (glosses.isNotEmpty) return glosses;
      }
      if (item is String && item.isNotEmpty) return [item];
    }

    // Fallback: plain string list
    return raw.whereType<String>().where((s) => s.isNotEmpty).toList();
  }

  /// Recursively walks the structured-content tree looking for the cccedict
  /// definition <ul> and extracts its <li> text nodes.
  static List<String> _findDefinitionList(dynamic node) {
    if (node is List) {
      for (final child in node) {
        final result = _findDefinitionList(child);
        if (result.isNotEmpty) return result;
      }
      return [];
    }
    if (node is! Map) return [];

    final data = node['data'];
    if (data is Map && data['cccedict'] == 'definition') {
      final content = node['content'];
      if (content is List) {
        return content
            .where((li) => li is Map && li['tag'] == 'li')
            .map<String>((li) => _extractText(li['content']))
            .where((s) => s.isNotEmpty)
            .toList();
      }
    }

    // Recurse into children
    return _findDefinitionList(node['content']);
  }

  static String _extractText(dynamic node) {
    if (node is String) return node;
    if (node is List) return node.map(_extractText).join();
    if (node is Map) return _extractText(node['content']);
    return '';
  }
}
