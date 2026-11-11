import '../models/dictionary_entry.dart';

class Segment {
  final String text;
  final DictionaryEntry? entry;
  final bool isPunctuation;

  const Segment({required this.text, this.entry, this.isPunctuation = false});

  bool get isKnown => entry != null;
}

class SegmentationService {
  final Map<String, DictionaryEntry> _dict;

  static const int _maxWordLen = 6;
  static final _punctuation = RegExp(r'[\p{P}\p{Z}\s]', unicode: true);

  SegmentationService(this._dict);

  List<Segment> segment(String text) {
    final segments = <Segment>[];
    int i = 0;
    while (i < text.length) {
      final codeUnit = text.codeUnitAt(i);
      final charLength =
          codeUnit >= 0xD800 &&
              codeUnit <= 0xDBFF &&
              i + 1 < text.length &&
              text.codeUnitAt(i + 1) >= 0xDC00 &&
              text.codeUnitAt(i + 1) <= 0xDFFF
          ? 2
          : 1;
      final char = text.substring(i, i + charLength);

      if (_isPunctuation(char)) {
        segments.add(Segment(text: char, isPunctuation: true));
        i += char.length;
        continue;
      }

      int matchLen = char.length;
      DictionaryEntry? matchEntry;

      for (int len = _maxWordLen; len >= 1; len--) {
        if (i + len > text.length) continue;
        final candidate = text.substring(i, i + len);
        final entry = _dict[candidate];
        if (entry != null) {
          matchLen = len;
          matchEntry = entry;
          break;
        }
      }

      segments.add(
        Segment(text: text.substring(i, i + matchLen), entry: matchEntry),
      );
      i += matchLen;
    }
    return segments;
  }

  bool _isPunctuation(String char) => _punctuation.hasMatch(char);
}
