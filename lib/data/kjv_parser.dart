import '../models/verse.dart';

class KjvParser {
  static final _verseRef = RegExp(r'(\d+):(\d+)(?:\s+|$)');

  static const Map<String, String> _titleToAbbr = {
    'The First Book of Moses': 'Gen',
    'The Second Book of Moses': 'Exod',
    'The Third Book of Moses': 'Lev',
    'The Fourth Book of Moses': 'Num',
    'The Fifth Book of Moses': 'Deut',
    'The Book of Joshua': 'Josh',
    'The Book of Judges': 'Judg',
    'The Book of Ruth': 'Ruth',
    'The First Book of Samuel': '1Sam',
    'The Second Book of Samuel': '2Sam',
    'The First Book of the Kings': '1Kgs',
    'The Second Book of the Kings': '2Kgs',
    'The First Book of the Chronicles': '1Chr',
    'The Second Book of the Chronicles': '2Chr',
    'Ezra': 'Ezra',
    'The Book of Nehemiah': 'Neh',
    'The Book of Esther': 'Esth',
    'The Book of Job': 'Job',
    'The Book of Psalms': 'Ps',
    'The Proverbs': 'Prov',
    'Ecclesiastes': 'Eccl',
    'The Song of Solomon': 'Song',
    'The Book of the Prophet Isaiah': 'Isa',
    'The Book of the Prophet Jeremiah': 'Jer',
    'The Lamentations of Jeremiah': 'Lam',
    'The Book of the Prophet Ezekiel': 'Ezek',
    'The Book of Daniel': 'Dan',
    'Hosea': 'Hos',
    'Joel': 'Joel',
    'Amos': 'Amos',
    'Obadiah': 'Obad',
    'Jonah': 'Jonah',
    'Micah': 'Mic',
    'Nahum': 'Nah',
    'Habakkuk': 'Hab',
    'Zephaniah': 'Zeph',
    'Haggai': 'Hag',
    'Zechariah': 'Zech',
    'Malachi': 'Mal',
    'The Gospel According to Saint Matthew': 'Matt',
    'The Gospel According to Saint Mark': 'Mark',
    'The Gospel According to Saint Luke': 'Luke',
    'The Gospel According to Saint John': 'John',
    'The Acts of the Apostles': 'Acts',
    'The Epistle of Paul the Apostle to the Romans': 'Rom',
    'The First Epistle of Paul the Apostle to the Corinthians': '1Cor',
    'The Second Epistle of Paul the Apostle to the Corinthians': '2Cor',
    'The Epistle of Paul the Apostle to the Galatians': 'Gal',
    'The Epistle of Paul the Apostle to the Ephesians': 'Eph',
    'The Epistle of Paul the Apostle to the Philippians': 'Phil',
    'The Epistle of Paul the Apostle to the Colossians': 'Col',
    'The First Epistle of Paul the Apostle to the Thessalonians': '1Thess',
    'The Second Epistle of Paul the Apostle to the Thessalonians': '2Thess',
    'The First Epistle of Paul the Apostle to Timothy': '1Tim',
    'The Second Epistle of Paul the Apostle to Timothy': '2Tim',
    'The Epistle of Paul the Apostle to Titus': 'Titus',
    'The Epistle of Paul the Apostle to Philemon': 'Phlm',
    'The Epistle of Paul the Apostle to the Hebrews': 'Heb',
    'The General Epistle of James': 'Jas',
    'The First Epistle General of Peter': '1Pet',
    'The Second General Epistle of Peter': '2Pet',
    'The First Epistle General of John': '1John',
    'The Second Epistle General of John': '2John',
    'The Third Epistle General of John': '3John',
    'The General Epistle of Jude': 'Jude',
    'The Revelation of Saint John the Divine': 'Rev',
  };

  /// Safe to run in a compute() isolate.
  static Map<String, List<Verse>> parse(String rawText) {
    final result = <String, List<Verse>>{};

    String? currentAbbr;
    int? currentChapter;
    int? currentVerse;
    final buffer = StringBuffer();

    void flushVerse() {
      final abbr = currentAbbr;
      final ch = currentChapter;
      final vNum = currentVerse;
      if (abbr == null || ch == null || vNum == null) return;
      final text = buffer.toString().trim();
      if (text.isEmpty) return;
      result
          .putIfAbsent(abbr, () => [])
          .add(
            Verse(
              bookAbbr: abbr,
              chapter: ch,
              verse: vNum,
              rawText: text,
              text: text,
            ),
          );
      buffer.clear();
    }

    // Splits a line on verse refs (e.g. "text 3:2 more" or "3:1 text").
    // Handles verse refs mid-line (KJV format runs verses together in paragraphs).
    void processLine(String line) {
      if (currentAbbr == null) return;
      int pos = 0;
      for (final m in _verseRef.allMatches(line)) {
        if (m.start > pos && currentVerse != null) {
          final before = line.substring(pos, m.start).trim();
          if (before.isNotEmpty) {
            if (buffer.isNotEmpty) buffer.write(' ');
            buffer.write(before);
          }
        }
        flushVerse();
        currentChapter = int.parse(m.group(1)!);
        currentVerse = int.parse(m.group(2)!);
        pos = m.end;
      }
      if (currentVerse != null && pos < line.length) {
        final remaining = line.substring(pos).trim();
        if (remaining.isNotEmpty) {
          if (buffer.isNotEmpty) buffer.write(' ');
          buffer.write(remaining);
        }
      }
    }

    // Strip BOM if present
    var text = rawText;
    if (text.startsWith('﻿')) text = text.substring(1);

    var skipAlternateTitle = false;
    for (final raw in text.split('\n')) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      // Project Gutenberg's licence follows the last verse.
      if (trimmed.startsWith('*** END OF THE PROJECT GUTENBERG')) break;
      if (skipAlternateTitle) {
        skipAlternateTitle = false;
        continue;
      }
      if (trimmed == 'Otherwise Called:' || trimmed == 'Commonly Called:') {
        skipAlternateTitle = true;
        continue;
      }

      // Check for book title
      String? matchedAbbr;
      for (final entry in _titleToAbbr.entries) {
        if ((trimmed == entry.key || trimmed.startsWith('${entry.key}:'))) {
          matchedAbbr = entry.value;
          break;
        }
      }
      if (matchedAbbr != null) {
        flushVerse();
        currentAbbr = matchedAbbr;
        currentChapter = null;
        currentVerse = null;
        continue;
      }

      processLine(trimmed);
    }
    flushVerse();

    return result;
  }
}
