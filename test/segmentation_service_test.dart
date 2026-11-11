import 'package:acquiro/data/dictionary_loader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/services/segmentation_service.dart';

void main() {
  late SegmentationService seg;

  setUp(() {
    final dict = <String, DictionaryEntry>{
      '创造': const DictionaryEntry(
        term: '创造',
        reading: 'chuàng zào',
        glosses: ['to create'],
      ),
      '天地': const DictionaryEntry(
        term: '天地',
        reading: 'tiān dì',
        glosses: ['heaven and earth'],
      ),
      '神': const DictionaryEntry(
        term: '神',
        reading: 'shén',
        glosses: ['God', 'spirit'],
      ),
      '起初': const DictionaryEntry(
        term: '起初',
        reading: 'qǐ chū',
        glosses: ['in the beginning'],
      ),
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

  test('unknown supplementary characters remain whole tokens', () {
    final result = seg.segment('神𠮷😀');
    expect(result.map((s) => s.text), ['神', '𠮷', '😀']);
  });

  test('fullwidth letters and digits are not punctuation', () {
    final result = seg.segment('Ａ１，');
    expect(result.map((s) => s.isPunctuation), [false, false, true]);
  });

  test('ASCII punctuation and whitespace are separators', () {
    final result = seg.segment('神: 创造!');
    expect(result.where((s) => s.isPunctuation).map((s) => s.text), [
      ':',
      ' ',
      '!',
    ]);
  });

  test('empty string returns empty list', () {
    expect(seg.segment(''), isEmpty);
  });

  test('biblical overrides keep cedar wood as one token', () {
    final index = DictionaryLoader.buildIndex(const <String>[]);
    final result = SegmentationService(index).segment('香柏木');

    expect(result, hasLength(1));
    expect(result.single.text, '香柏木');
    expect(result.single.entry?.glosses, contains('cedar wood'));
  });

  test('biblical overrides prevent cedar wood splitting into surnames', () {
    final index = DictionaryLoader.buildIndex(const <String>[]);
    final result = SegmentationService(index).segment('柏木');

    expect(result, hasLength(1));
    expect(result.single.text, '柏木');
    expect(result.single.entry?.glosses, contains('cedar wood'));
  });
}
