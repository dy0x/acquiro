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
  static final _punctuation = RegExp(r'[　-〿＀-￯，。！？；：、「」『』（）【】…—～·""'']');

  SegmentationService(this._dict);

  List<Segment> segment(String text) {
    final segments = <Segment>[];
    int i = 0;
    while (i < text.length) {
      final char = text[i];

      if (_isPunctuation(char)) {
        segments.add(Segment(text: char, isPunctuation: true));
        i++;
        continue;
      }

      int matchLen = 1;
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

      segments.add(Segment(
        text: text.substring(i, i + matchLen),
        entry: matchEntry,
      ));
      i += matchLen;
    }
    return segments;
  }

  bool _isPunctuation(String char) => _punctuation.hasMatch(char);
}
