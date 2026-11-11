import '../models/transcript.dart';

List<TranscriptSegment> transcriptChunks(List<TranscriptSegment> segments) => [
  for (final segment in segments) ..._split(segment),
];

List<TranscriptSegment> _split(TranscriptSegment segment) {
  final text = segment.text;
  final chunks = <TranscriptSegment>[];
  var start = 0;
  var length = 0;
  final boundaries = RegExp(r'[。！？!?；;\n]');
  final clauses = RegExp(r'[，,、：:\s]');
  void append(int end) {
    chunks.add(
      TranscriptSegment(
        id: start == 0 ? segment.id : '${segment.id}/$start',
        text: text.substring(start, end),
        startMs: segment.startMs,
        endMs: segment.endMs,
        isFinal: segment.isFinal,
      ),
    );
    start = end;
    length = 0;
  }

  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    length += char.length;
    final end = start + length;
    if (boundaries.hasMatch(char) || (length >= 40 && clauses.hasMatch(char))) {
      append(end);
    }
  }
  if (start < text.length) append(text.length);
  return chunks;
}
