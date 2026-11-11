import 'package:acquiro/models/transcript.dart';
import 'package:acquiro/services/transcript_chunks.dart';
import 'package:flutter_test/flutter_test.dart';

TranscriptSegment segment(String text, {bool finalText = false}) =>
    TranscriptSegment(
      id: 'one',
      text: text,
      startMs: 123,
      endMs: 12300,
      isFinal: finalText,
    );

void main() {
  test(
    'long speech preserves every character, order, Unicode and unique IDs',
    () {
      final text = '今天我们学习中文。神爱世人！𬸊鸟也在这里；' * 20;
      final chunks = transcriptChunks([segment(text, finalText: true)]);
      expect(chunks.map((s) => s.text).join(), text);
      expect(chunks.map((s) => s.id).toSet().length, chunks.length);
      expect(chunks.every((s) => s.isFinal && s.startMs == 123), isTrue);
      expect(chunks.every((s) => s.text.length < 40), isTrue);
    },
  );

  test(
    'revisions replace derived chunks without retaining obsolete content',
    () {
      final before = transcriptChunks([segment('第一句。未完成')]);
      final after = transcriptChunks([segment('第一句。修正后的第二句。')]);
      expect(after.first.id, before.first.id);
      expect(after.map((s) => s.text).join(), '第一句。修正后的第二句。');
      expect(after.every((s) => !s.isFinal), isTrue);
    },
  );

  test(
    'long clauses split at a boundary without cutting unpunctuated words',
    () {
      final clause = '甲' * 45;
      final chunks = transcriptChunks([segment('$clause，后面的句子')]);
      expect(chunks.map((s) => s.text), ['$clause，', '后面的句子']);
      expect(transcriptChunks([segment(clause)]).single.text, clause);
    },
  );
}
