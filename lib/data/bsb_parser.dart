import '../models/book.dart';
import '../models/verse.dart';

class BsbParser {
  static Map<String, List<Verse>> parse(String raw) {
    final metadata = {for (final book in kBookMetadata) book.en: book};
    final pattern = RegExp(r'^(.+) (\d+):(\d+)\t(.+)$');
    final result = <String, List<Verse>>{};
    for (final line in raw.split('\n')) {
      final match = pattern.firstMatch(line.trim());
      if (match == null) continue;
      final book = metadata[match[1]] ?? metadata['${match[1]}s'];
      if (book == null) throw FormatException('Unknown BSB book: ${match[1]}');
      final text = match[4]!;
      result
          .putIfAbsent(book.abbr, () => [])
          .add(
            Verse(
              bookAbbr: book.abbr,
              chapter: int.parse(match[2]!),
              verse: int.parse(match[3]!),
              rawText: text,
              text: text,
            ),
          );
    }
    return result;
  }
}
