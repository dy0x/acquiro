import 'package:acquiro/services/labeled_ai_sections.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('handles inline labels, brackets and echoed input', () {
    final result = parseLabeledAiSections(
      'Meaning: [place]\nGrammar: [relative pronoun]\nContext: [location]\n\nData: \"passage\"',
      ['Meaning', 'Grammar', 'Context'],
    );
    expect(result, {
      'Meaning': 'place',
      'Grammar': 'relative pronoun',
      'Context': 'location',
    });
  });
}
