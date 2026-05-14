import 'dart:convert';

import '../models/dictionary_entry.dart';

class GreekDictionaryLoader {
  static Map<String, DictionaryEntry> buildIndex(String jsonString) {
    final raw = jsonDecode(jsonString) as Map<String, dynamic>;
    final out = <String, DictionaryEntry>{};

    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is! Map<String, dynamic>) continue;
      final term = value['term'];
      final reading = value['reading'];
      final glosses = value['glosses'];
      if (term is! String || reading is! String || glosses is! List) continue;
      final parsedGlosses = glosses
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .toList();
      if (parsedGlosses.isEmpty) continue;
      out[entry.key] = DictionaryEntry(
        term: term,
        reading: reading,
        glosses: parsedGlosses,
      );
    }

    return out;
  }
}
