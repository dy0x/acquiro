import '../models/verse.dart';

class VulgateParser {
  /// Parses vulgate.txt (tab-separated: abbr\tchapter\tverse\ttext).
  /// Safe to run in a compute() isolate.
  static Map<String, List<Verse>> parse(String rawText) {
    final result = <String, List<Verse>>{};
    for (final line in rawText.split('\n')) {
      final parts = line.split('\t');
      if (parts.length < 4) continue;
      final abbr = parts[0].trim();
      final chapter = int.tryParse(parts[1].trim());
      final verse = int.tryParse(parts[2].trim());
      final text = parts.sublist(3).join('\t').trim();
      if (abbr.isEmpty || chapter == null || verse == null || text.isEmpty) {
        continue;
      }
      result
          .putIfAbsent(abbr, () => [])
          .add(
            Verse(
              bookAbbr: abbr,
              chapter: chapter,
              verse: verse,
              rawText: text,
              text: text,
            ),
          );
    }
    return result;
  }
}
