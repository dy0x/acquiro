import 'package:flutter_test/flutter_test.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/services/segmentation_service.dart';

void main() {
  late SegmentationService seg;

  setUp(() {
    final dict = <String, DictionaryEntry>{
      '创造': const DictionaryEntry(term: '创造', reading: 'chuàng zào', glosses: ['to create']),
      '天地': const DictionaryEntry(term: '天地', reading: 'tiān dì', glosses: ['heaven and earth']),
      '神': const DictionaryEntry(term: '神', reading: 'shén', glosses: ['God', 'spirit']),
      '起初': const DictionaryEntry(term: '起初', reading: 'qǐ chū', glosses: ['in the beginning']),
    };
    seg = SegmentationService(dict);
  });

  test('segments known two-character words', () {
    final result = seg.segment('创造天地');
    expect(result[0].text, '创造');
    expect(result[0].entry?.reading, 'chuàng zào');
    expect(result[1].text, '天地');
  });

  test('single-char fallback for unknown characters', () {
    final result = seg.segment('地');
    expect(result.length, 1);
    expect(result[0].text, '地');
    expect(result[0].entry, isNull);
  });

  test('punctuation is a separate segment', () {
    final result = seg.segment('神，创造');
    final punct = result.firstWhere((s) => s.text == '，');
    expect(punct.isPunctuation, isTrue);
  });

  test('prefers longer match (起初 over 起)', () {
    final result = seg.segment('起初神创造天地');
    expect(result[0].text, '起初');
    expect(result[1].text, '神');
  });

  test('empty string returns empty list', () {
    expect(seg.segment(''), isEmpty);
  });
}
