import 'package:acquiro/services/example_sentences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('does not present repeated single-word translations as examples', () {
    final examples = parseExampleSentences(
      'Source: 那里\nEnglish: There\nSource: 那里\nEnglish: There',
      selectedWord: '那里',
    );
    expect(examples, isEmpty);
  });
  test('keeps complete bilingual pairs and caps the list at three', () {
    final examples = parseExampleSentences('''
Source: 你好。
English: Hello.

Source: 他很好。
English: He is well.
Source: 好。
English: Good.
Source: 再见。
English: Goodbye.
''');
    expect(examples.length, 3);
    expect(examples.first.source, '你好。');
    expect(examples.first.english, 'Hello.');
  });

  test('ignores incomplete pairs and unrelated text', () {
    expect(parseExampleSentences('English: Orphan\nSource: 你好。'), isEmpty);
    expect(parseExampleSentences('Source: \nEnglish: Hello.'), isEmpty);
    expect(parseExampleSentences('No examples available.'), isEmpty);
  });
}
