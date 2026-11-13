import 'package:acquiro/services/sentence_breakdown.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses the inline labels shown on iPhone', () {
    final items = parseSentenceBreakdown(
      'Phrase: 长老和审判官就要出去; Meaning: The elders leave; Grammar: A clause.',
    );
    expect(items.single.segment, '长老和审判官就要出去');
    expect(items.single.meaning, 'The elders leave');
    expect(items.single.explanation, 'A clause.');
  });
  test('inline Apple labels keep meanings with their own phrases', () {
    final items = parseSentenceBreakdown('''
Sentence breakdown:

[source phrase] "于是地发生了青草"
Meaning: "The earth brought forth grass."
Explanation: "Describes what grew."

[source phrase] "神看着是好的"
Meaning: "God saw that it was good."
Explanation: "Describes God's judgment."
''');
    expect(items.length, 2);
    expect(items.first.segment, '于是地发生了青草');
    expect(items.first.meaning, 'The earth brought forth grass.');
    expect(items.last.meaning, 'God saw that it was good.');
  });

  test('standalone labels and wrapped notes stay within each item', () {
    final items = parseSentenceBreakdown('''
起初
Meaning:
In the beginning
Explanation:
Sets the time
of the action.

神
Meaning:
God
Explanation:
The subject.
''');
    expect(items.length, 2);
    expect(items.first.explanation, 'Sets the time of the action.');
    expect(items.first.meaning, 'In the beginning');
  });

  test('new phrase format needs no blank separators', () {
    final items = parseSentenceBreakdown('''
Phrase: 起初
Meaning: In the beginning
Grammar: Sets the time.
Phrase: 神
Meaning: God
Grammar: The subject.
''');
    expect(items.length, 2);
    expect(items.last.segment, '神');
    expect(items.last.explanation, 'The subject.');
  });
}
