import '../models/book.dart';
import '../models/verse.dart';

class VplParser {
  static final _linePattern = RegExp(r'^([1-3A-Z]{3})\s+(\d+):(\d+)\s+(.*)$');

  static Map<String, List<Verse>> parse(String raw) {
    final out = <String, List<Verse>>{};
    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final match = _linePattern.firstMatch(trimmed);
      if (match == null) continue;

      final code = match.group(1)!;
      final meta = kBookMetadataByVplCode[code];
      if (meta == null) continue;

      final chapter = int.tryParse(match.group(2)!);
      final verseNum = int.tryParse(match.group(3)!);
      final text = match.group(4)!.trim();
      if (chapter == null || verseNum == null || text.isEmpty) continue;

      out
          .putIfAbsent(meta.abbr, () => [])
          .add(
            Verse(
              bookAbbr: meta.abbr,
              chapter: chapter,
              verse: verseNum,
              rawText: text,
              text: text,
            ),
          );
    }
    return out;
  }
}
