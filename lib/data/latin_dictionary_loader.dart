import 'dart:convert';

import '../models/dictionary_entry.dart';

typedef LatinIndex = ({
  Map<String, DictionaryEntry> lemmas,
  Map<String, List<String>> redirects,
});

class LatinDictionaryLoader {
  /// Builds lemma and redirect indices from compact Latin Yomitan term_bank files.
  /// Safe to run in a compute() isolate.
  static LatinIndex buildIndex(List<String> jsonStrings) {
    final lemmas = <String, DictionaryEntry>{};
    final redirects = <String, List<String>>{};

    for (final jsonStr in jsonStrings) {
      final rows = jsonDecode(jsonStr) as List<dynamic>;
      for (final row in rows) {
        final term = row[0] as String;
        final tags = row[2] as String;

        if (tags.contains('non-lemma')) {
          final lemmaName = row[5];
          if (lemmaName is String && lemmaName.isNotEmpty) {
            final targets = redirects.putIfAbsent(term.toLowerCase(), () => []);
            if (!targets.contains(lemmaName)) targets.add(lemmaName);
          }
        } else {
          if (lemmas.containsKey(term)) continue;
          final reading = row[1] as String;
          final defs = row[5];
          final glosses = defs is List
              ? defs.whereType<String>().where((s) => s.isNotEmpty).toList()
              : <String>[];
          if (glosses.isEmpty) continue;
          final entry = DictionaryEntry(
            term: term,
            reading: reading,
            glosses: glosses,
          );
          lemmas[term] = entry;
          final norm = _stripMacrons(term);
          if (norm != term) lemmas.putIfAbsent(norm, () => entry);
          final lower = term.toLowerCase();
          if (lower != term) lemmas.putIfAbsent(lower, () => entry);
          final lowerNorm = _stripMacrons(lower);
          if (lowerNorm != lower && lowerNorm != norm) {
            lemmas.putIfAbsent(lowerNorm, () => entry);
          }
        }
      }
    }

    return (lemmas: lemmas, redirects: redirects);
  }

  static String _stripMacrons(String s) => s
      .replaceAll('ā', 'a')
      .replaceAll('ē', 'e')
      .replaceAll('ī', 'i')
      .replaceAll('ō', 'o')
      .replaceAll('ū', 'u')
      .replaceAll('Ā', 'A')
      .replaceAll('Ē', 'E')
      .replaceAll('Ī', 'I')
      .replaceAll('Ō', 'O')
      .replaceAll('Ū', 'U');
}
