class ChineseTones {
  static final _syllable = RegExp(
    r'^(?:(?:zh|ch|sh|[bpmfdtnlgkhjqxrzcswy])?(?:iang|iong|uang|ueng|ang|eng|ing|ong|iao|uai|ian|uan|ai|ei|ao|ou|an|en|in|un|ia|ie|ua|uo|ue|iu|ui|a|o|e|i|u|er|m|n|ng)|[nl](?:van|vn|ve|v))[0-5]?$',
  );
  static const _marked = ['āēīōūǖ', 'áéíóúǘ', 'ǎěǐǒǔǚ', 'àèìòùǜ'];
  static const _plain = 'aeiouv';

  static List<int>? forReading(String reading, int characterCount) =>
      syllablesForReading(reading, characterCount)?.map(_toneFor).toList();

  static int _toneFor(String syllable) {
    final digit = int.tryParse(syllable.substring(syllable.length - 1));
    if (digit != null) return digit == 0 ? 5 : digit;
    for (var tone = 0; tone < _marked.length; tone++) {
      if (syllable.runes.any(
        (rune) => _marked[tone].contains(String.fromCharCode(rune)),
      )) {
        return tone + 1;
      }
    }
    return 5;
  }

  static List<String>? syllablesForReading(String reading, int characterCount) {
    final chunks = reading
        .toLowerCase()
        .split(RegExp(r"[\s'’·-]+"))
        .where((chunk) => chunk.isNotEmpty)
        .toList();
    final input = chunks.join();
    final boundaries = <int>[];
    var cursor = 0;
    for (final chunk in chunks) {
      cursor += chunk.length;
      boundaries.add(cursor);
    }
    if (input.isEmpty || characterCount == 0 || input.length > 100) return null;
    final memo = <(int, int), List<String>?>{};
    List<String>? parse(int start, int remaining) {
      if (remaining == 0) return start == input.length ? <String>[] : null;
      if (start == input.length) return null;
      final key = (start, remaining);
      if (memo.containsKey(key)) return memo[key];
      final boundary = boundaries.firstWhere((offset) => offset > start);
      for (var end = (start + 7).clamp(0, boundary); end > start; end--) {
        final part = input.substring(start, end);
        var normalized = '';
        var marks = 0;
        for (final rune in part.runes) {
          final char = String.fromCharCode(rune);
          var base = char == 'ü' ? 'v' : char;
          for (var t = 0; t < _marked.length; t++) {
            final index = _marked[t].indexOf(char);
            if (index >= 0) {
              base = _plain[index];
              marks++;
            }
          }
          normalized += base;
        }
        if (marks > 1 || !_syllable.hasMatch(normalized)) continue;
        final tail = parse(end, remaining - 1);
        if (tail != null) return memo[key] = [part, ...tail];
      }
      memo[key] = null;
      return null;
    }

    return parse(0, characterCount);
  }
}
