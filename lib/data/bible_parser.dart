import '../models/verse.dart';

class BibleParser {
  static final _versePattern = RegExp(r'^([A-Za-z0-9]+)\.(\d+):(\d+)\s+(.+)$');

  /// Parses CUVS.txt content into a map of bookAbbr -> list of verses.
  /// Safe to run in a compute() isolate.
  static Map<String, List<Verse>> parse(String rawText) {
    final result = <String, List<Verse>>{};

    for (final line in rawText.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      final match = _versePattern.firstMatch(trimmed);
      if (match == null) continue;

      final abbr = match.group(1)!;
      final chapter = int.parse(match.group(2)!);
      final verseNum = int.parse(match.group(3)!);
      final rawVerseText = match.group(4)!;
      final compactText = rawVerseText.replaceAll(' ', '');

      result
          .putIfAbsent(abbr, () => [])
          .add(
            Verse(
              bookAbbr: abbr,
              chapter: chapter,
              verse: verseNum,
              rawText: rawVerseText,
              text: compactText,
            ),
          );
    }

    return result;
  }
}
