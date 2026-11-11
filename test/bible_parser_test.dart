import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:acquiro/data/bible_parser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bundled CUV preserves repaired characters throughout the Bible',
    () async {
      final raw = await rootBundle.loadString('assets/data/CUVS.txt');
      expect(raw, isNot(contains('?')));
      expect(raw, isNot(contains('\uFFFD')));
      final books = BibleParser.parse(raw);
      String verse(String book, int chapter, int number) => books[book]!
          .firstWhere((v) => v.chapter == chapter && v.verse == number)
          .text;
      expect(books, hasLength(66));
      expect(
        RegExp(r'^\w+\.\d+:\d+ ', multiLine: true).allMatches(raw),
        hasLength(31101),
      );
      expect(verse('Rom', 14, 10), endsWith('因我们都要站在神的台前。'));
      expect(verse('Gen', 6, 17), contains('洪水泛滥'));
      expect(verse('Exod', 25, 31), contains('灯台'));
      expect(verse('Ps', 89, 15), contains('光里行走'));
      expect(verse('Ps', 105, 44), contains('承受众民'));
      expect(verse('Jer', 4, 31), contains('挓挲手'));
    },
  );

  late Map<String, dynamic> parsed;

  setUpAll(() {
    const sample = '''
Some license header text
创 世 记
Gen.1:1 起 初 ， 神 创 造 天 地 。
Gen.1:2 地 是 空 虚 混 沌 ， 渊 面 黑 暗 ；
Gen.1:3 神 说 ： 要 有 光 ， 就 有 了 光 。
Gen.2:1 天 地 万 物 都 造 齐 了 。
Matt.1:1 亚 伯 拉 罕 的 后 裔 ， 大 卫 的 子 孙 ， 耶 稣 基 督 的 家 谱 ：
1Chr.1:1 亚 当 ， 塞 特 ， 以 挪 士 ，
''';
    parsed = BibleParser.parse(sample);
  });

  test('parses Genesis verses', () {
    final genVerses = parsed['Gen']!;
    expect(genVerses.length, 4);
  });

  test('Gen 1:1 compact text strips spaces', () {
    final gen = parsed['Gen']!;
    final v1 = gen.firstWhere((v) => v.chapter == 1 && v.verse == 1);
    expect(v1.text, '起初，神创造天地。');
  });

  test('parses books with digit prefixes', () {
    expect(parsed.containsKey('1Chr'), isTrue);
    expect(parsed['1Chr']!.length, 1);
  });

  test('parses New Testament', () {
    expect(parsed.containsKey('Matt'), isTrue);
    expect(parsed['Matt']![0].verse, 1);
  });

  test('skips header lines and blank lines', () {
    expect(parsed.containsKey('创'), isFalse);
    expect(parsed.containsKey('Some'), isFalse);
  });

  test('verse chapter and number are correct', () {
    final gen = parsed['Gen']!;
    final ch2v1 = gen.firstWhere((v) => v.chapter == 2 && v.verse == 1);
    expect(ch2v1.text, '天地万物都造齐了。');
  });
}
