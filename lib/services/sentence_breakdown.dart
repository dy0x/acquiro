class SentenceBreakdownItem {
  final String segment;
  final String meaning;
  final String explanation;

  const SentenceBreakdownItem({
    required this.segment,
    required this.meaning,
    required this.explanation,
  });
}

List<SentenceBreakdownItem> parseSentenceBreakdown(String text) {
  final items = <SentenceBreakdownItem>[];
  var segment = '';
  var meaning = '';
  var explanation = '';
  var field = 'segment';
  var boundary = false;

  String clean(String value) {
    var result = value.trim();
    if (result.length > 1 &&
        ((result.startsWith('"') && result.endsWith('"')) ||
            (result.startsWith('“') && result.endsWith('”')))) {
      result = result.substring(1, result.length - 1).trim();
    }
    return result;
  }

  void flush() {
    if (segment.isNotEmpty && meaning.isNotEmpty) {
      items.add(
        SentenceBreakdownItem(
          segment: clean(segment),
          meaning: clean(meaning),
          explanation: clean(explanation),
        ),
      );
    }
    segment = '';
    meaning = '';
    explanation = '';
    field = 'segment';
  }

  final label = RegExp(
    r'^(Phrase|Source phrase|Meaning|Explanation|Grammar):\s*(.*)$',
    caseSensitive: false,
  );
  final normalized = text.replaceAllMapped(
    RegExp(
      r'[;；]\s*(?=(?:Phrase|Source phrase|Meaning|Explanation|Grammar):)',
      caseSensitive: false,
    ),
    (_) => '\n',
  );
  for (final raw in normalized.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      boundary = true;
      continue;
    }
    if (RegExp(
      r'^Sentence breakdown:?$',
      caseSensitive: false,
    ).hasMatch(line)) {
      continue;
    }
    final match = label.firstMatch(line);
    if (match != null) {
      final name = match[1]!.toLowerCase();
      if (name == 'phrase' || name == 'source phrase') {
        flush();
        segment = match[2]!;
      } else {
        field = name == 'meaning' ? 'meaning' : 'explanation';
        if (field == 'meaning') {
          meaning = match[2]!;
        } else {
          explanation = match[2]!;
        }
      }
      boundary = false;
      continue;
    }
    final source = line.replaceFirst(
      RegExp(r'^\[source phrase\]\s*', caseSensitive: false),
      '',
    );
    if (field == 'explanation' &&
        meaning.isNotEmpty &&
        (boundary || source != line)) {
      flush();
      segment = source;
    } else if (field == 'explanation') {
      explanation = '$explanation $line'.trim();
    } else if (field == 'meaning') {
      meaning = '$meaning $line'.trim();
    } else {
      segment = '$segment $source'.trim();
    }
    boundary = false;
  }
  flush();
  return items;
}
