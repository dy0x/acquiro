import 'dart:convert';

import '../models/dictionary_entry.dart';
import 'chinese_dictionary_overrides.dart';

class DictionaryLoader {
  /// Builds a term→entry map from Yomitan term_bank JSON strings.
  /// Safe to run in a compute() isolate.
  static Map<String, DictionaryEntry> buildIndex(dynamic payload) {
    final map = <String, DictionaryEntry>{};
    final normalizedPayload = switch (payload) {
      List _ => <String, dynamic>{'terms': payload},
      Map<String, dynamic> _ => payload,
      Map _ => payload.map((key, value) => MapEntry(key.toString(), value)),
      _ => const <String, dynamic>{},
    };
    final jsonStrings =
        (normalizedPayload['terms'] as List?)?.cast<String>() ??
        const <String>[];
    final metaPayloads =
        (normalizedPayload['meta'] as List?)
            ?.whereType<Map>()
            .map(
              (item) => item.map(
                (key, value) => MapEntry(key.toString(), value.toString()),
              ),
            )
            .toList() ??
        const <Map<String, String>>[];

    for (final jsonStr in jsonStrings) {
      final List<dynamic> rows = jsonDecode(jsonStr) as List<dynamic>;
      for (final row in rows) {
        final term = row[0] as String;

        final reading = row[1] as String;
        final glosses = _extractGlosses(row[5]);
        if (glosses.isEmpty) continue;

        final existing = map[term];
        final candidate = DictionaryEntry(
          term: term,
          reading: reading,
          glosses: glosses,
        );
        if (existing == null) {
          map[term] = candidate;
          continue;
        }
        final entries = [
          existing.copyWith(alternatives: []),
          ...existing.alternatives,
        ];
        if (entries.any(
          (entry) =>
              entry.reading == reading &&
              jsonEncode(entry.glosses) == jsonEncode(glosses),
        )) {
          continue;
        }
        if (_isSecondaryEntry(existing.glosses) &&
            !_isSecondaryEntry(glosses)) {
          map[term] = candidate.copyWith(alternatives: entries);
        } else {
          map[term] = existing.copyWith(
            alternatives: [...existing.alternatives, candidate],
          );
        }
      }
    }

    _applyOverrides(map);
    _attachFrequencyData(map, metaPayloads);
    return map;
  }

  static bool _isSecondaryEntry(List<String> glosses) {
    return glosses.every((gloss) {
      final normalized = gloss.trim().toLowerCase();
      return normalized.startsWith('surname ') ||
          normalized.startsWith('abbr. for ') ||
          normalized.startsWith('abbreviation for ') ||
          normalized.startsWith('old variant of ') ||
          normalized.startsWith('variant of ') ||
          normalized.startsWith('archaic variant of ');
    });
  }

  static void _applyOverrides(Map<String, DictionaryEntry> map) {
    for (final override in ChineseDictionaryOverrides.entries.entries) {
      final existing = map[override.key];
      map[override.key] = override.value.copyWith(
        frequencies: existing?.frequencies,
        alternatives: existing == null
            ? []
            : [existing.copyWith(alternatives: []), ...existing.alternatives],
      );
    }
  }

  static void _attachFrequencyData(
    Map<String, DictionaryEntry> map,
    List<Map<String, String>> metaPayloads,
  ) {
    for (final metaPayload in metaPayloads) {
      final jsonStr = metaPayload['json'];
      if (jsonStr == null || jsonStr.isEmpty) continue;
      final source = metaPayload['source']?.trim() ?? '';
      final rows = jsonDecode(jsonStr);
      if (rows is! List) continue;

      for (final row in rows) {
        if (row is! List || row.length < 3) continue;
        final term = row[0];
        final mode = row[1];
        if (term is! String || mode != 'freq') continue;

        final entry = map[term];
        if (entry == null) continue;

        final frequency = _parseFrequency(row[2], source: source);
        if (frequency == null) continue;

        map[term] = entry.copyWith(
          frequencies: _mergeFrequencies(entry.frequencies, frequency),
        );
      }
    }
  }

  static List<DictionaryFrequency> _mergeFrequencies(
    List<DictionaryFrequency> current,
    DictionaryFrequency next,
  ) {
    final merged = [...current];
    final existingIndex = merged.indexWhere(
      (item) => item.source == next.source,
    );
    if (existingIndex == -1) {
      merged.add(next);
    } else {
      merged[existingIndex] = _pickPreferredFrequency(
        merged[existingIndex],
        next,
      );
    }
    merged.sort((a, b) {
      final sourceCompare = _sourcePriority(
        a.source,
      ).compareTo(_sourcePriority(b.source));
      if (sourceCompare != 0) return sourceCompare;
      final rankA = a.rank;
      final rankB = b.rank;
      if (rankA == null && rankB == null) return a.source.compareTo(b.source);
      if (rankA == null) return 1;
      if (rankB == null) return -1;
      final rankCompare = rankA.compareTo(rankB);
      return rankCompare != 0 ? rankCompare : a.source.compareTo(b.source);
    });
    return merged;
  }

  static int _sourcePriority(String source) {
    final lower = source.toLowerCase();
    if (lower.contains('cuv')) return 0;
    if (lower.contains('blcu')) return 1;
    return 2;
  }

  static DictionaryFrequency _pickPreferredFrequency(
    DictionaryFrequency current,
    DictionaryFrequency next,
  ) {
    final currentRank = current.rank;
    final nextRank = next.rank;
    if (currentRank == null) return nextRank == null ? current : next;
    if (nextRank == null) return current;
    return nextRank < currentRank ? next : current;
  }

  static DictionaryFrequency? _parseFrequency(
    dynamic raw, {
    required String source,
  }) {
    final rank = _extractRank(raw);
    final displayValue = _extractDisplayValue(raw);
    if (rank == null && displayValue.isEmpty) return null;
    return DictionaryFrequency(
      source: source,
      rank: rank,
      listSize: _extractListSize(displayValue),
      displayValue: displayValue.isEmpty && rank != null
          ? '#$rank'
          : displayValue,
    );
  }

  static int? _extractRank(dynamic raw) {
    if (raw is num) return raw.round();
    if (raw is String) return _extractRankFromString(raw);
    if (raw is Map) {
      return _extractRank(raw['value'] ?? raw['rank'] ?? raw['frequency']);
    }
    if (raw is List) {
      for (final value in raw) {
        final rank = _extractRank(value);
        if (rank != null) return rank;
      }
    }
    return null;
  }

  static String _extractDisplayValue(dynamic raw) {
    if (raw == null) return '';
    if (raw is String) return raw.trim();
    if (raw is num) return raw.toString();
    if (raw is Map) {
      final display = raw['displayValue'];
      if (display is String && display.trim().isNotEmpty) return display.trim();
      final value = raw['value'];
      if (value != null) return _extractDisplayValue(value);
      return '';
    }
    if (raw is List) {
      return raw
          .map(_extractDisplayValue)
          .where((part) => part.isNotEmpty)
          .join(' • ');
    }
    return raw.toString().trim();
  }

  static int? _extractListSize(String displayValue) {
    final match = RegExp(r'\b\d+\s*/\s*(\d+)\b').firstMatch(displayValue);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  static int? _extractRankFromString(String value) {
    final rankMatch = RegExp(r'(\d+)\s*/\s*\d+').firstMatch(value);
    if (rankMatch != null) {
      return int.tryParse(rankMatch.group(1)!);
    }
    final match = RegExp(r'\d+').firstMatch(value);
    if (match == null) return null;
    return int.tryParse(match.group(0)!);
  }

  static List<String> _extractGlosses(dynamic raw) {
    if (raw is! List) return [];

    for (final item in raw) {
      if (item is Map && item['type'] == 'structured-content') {
        final glosses = _findDefinitionList(item['content']);
        if (glosses.isNotEmpty) return glosses;
      }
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
