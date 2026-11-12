import 'dart:convert';
import 'dart:io';

import 'package:acquiro/data/dictionary_loader.dart';
import 'package:acquiro/data/dictionary_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('retains distinct readings and deduplicates identical rows', () {
    final rows = [
      ['行', 'xíng', '', '', 0, ['to walk']],
      ['行', 'háng', '', '', 0, ['row; profession']],
      ['行', 'xíng', '', '', 0, ['to walk']],
    ];
    final entry = DictionaryLoader.buildIndex([jsonEncode(rows)])['行']!;
    expect(entry.reading, 'xíng');
    expect(entry.alternatives.map((e) => e.reading), contains('háng'));
    expect(entry.dictionaryGlosses, contains('háng: row; profession'));
    expect(entry.copyWith(term: '行').alternatives, hasLength(2));
  });

  test('ordinary meanings replace surname and abbreviation entries', () {
    for (final reverse in [false, true]) {
      final rows = [
        [
          '水',
          'shuǐ',
          '',
          '',
          0,
          ['surname Shui'],
        ],
        [
          '水',
          'shuǐ',
          '',
          '',
          0,
          ['water', 'river'],
        ],
        [
          '日',
          'rì',
          '',
          '',
          0,
          ['abbr. for 日本[rìběn], Japan'],
        ],
        [
          '日',
          'rì',
          '',
          '',
          0,
          ['sun', 'day'],
        ],
        [
          '之',
          'zhī',
          '',
          '',
          0,
          ['surname Zhi'],
        ],
        [
          '之',
          'zhī',
          '',
          '',
          0,
          ['possessive particle', 'it'],
        ],
        [
          '王',
          'wáng',
          '',
          '',
          0,
          ['surname Wang'],
        ],
        [
          '以',
          'yǐ',
          '',
          '',
          0,
          ['old variant of 以[yǐ]'],
        ],
        [
          '以',
          'yǐ',
          '',
          '',
          0,
          ['to use', 'in order to'],
        ],
      ];
      final index = DictionaryLoader.buildIndex([
        jsonEncode(reverse ? rows.reversed.toList() : rows),
      ]);
      expect(index['水']!.glosses, ['water', 'river']);
      expect(index['日']!.glosses, ['sun', 'day']);
      expect(index['之']!.glosses, ['possessive particle', 'it']);
      expect(index['王']!.glosses, ['surname Wang']);
      expect(index['以']!.glosses, ['to use', 'in order to']);
    }
  });

  test('bundled common characters have ordinary meanings', () {
    final banks = Directory('assets/data/cedict_yomitan')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.contains('term_bank_'));
    final index = DictionaryLoader.buildIndex(
      banks.map((file) => file.readAsStringSync()).toList(),
    );
    expect(index['以']!.glosses, containsAll(['to use', 'in order to']));
    expect(index['日']!.glosses, containsAll(['sun', 'day']));
    expect(index['水']!.glosses, contains('water'));
    expect(index['之']!.glosses, contains('it'));
    expect(index['之']!.glosses.first, contains('possessive particle'));
  });

  test(
    'bundled Chinese dictionary retains BLCU ranks after asset relocation',
    () async {
      final repository = await DictionaryRepository.load();
      final frequency = repository
          .lookup('神')!
          .frequencies
          .singleWhere((frequency) => frequency.source == 'BLCUmixed');
      expect(frequency.rank, 1896);
    },
  );

  test('buildIndex parses term banks into a non-empty map', () {
    final dir = Directory('assets/data/cedict_yomitan');
    final banks = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.contains('term_bank_'))
        .toList();

    final jsonStrings = banks.map((f) => f.readAsStringSync()).toList();
    final index = DictionaryLoader.buildIndex(jsonStrings);

    expect(index, isNotEmpty);
    expect(index.length, greaterThan(10000));
  });

  test('创造 has correct reading and non-empty glosses', () {
    final dir = Directory('assets/data/cedict_yomitan');
    final banks = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.contains('term_bank_'))
        .toList();

    final jsonStrings = banks.map((f) => f.readAsStringSync()).toList();
    final index = DictionaryLoader.buildIndex(jsonStrings);

    final entry = index['创造'];
    expect(entry, isNotNull, reason: '创造 not found in dictionary');
    expect(entry!.reading, isNotEmpty);
    expect(entry.glosses, isNotEmpty);
    // Reading should be pinyin with tone marks or numbers
    expect(
      entry.reading.contains('造') ||
          entry.reading.contains('à') ||
          entry.reading.contains('4'),
      isTrue,
      reason: 'Reading should contain tone info: ${entry.reading}',
    );
  });

  test('神 (God) is in the dictionary', () {
    final dir = Directory('assets/data/cedict_yomitan');
    final banks = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.contains('term_bank_'))
        .toList();

    final jsonStrings = banks.map((f) => f.readAsStringSync()).toList();
    final index = DictionaryLoader.buildIndex(jsonStrings);

    final entry = index['神'];
    expect(entry, isNotNull);
    expect(
      entry!.glosses.any(
        (g) =>
            g.toLowerCase().contains('god') ||
            g.toLowerCase().contains('spirit'),
      ),
      isTrue,
      reason: 'Expected a god/spirit gloss, got: ${entry.glosses}',
    );
  });

  test('manual overrides can replace a less useful CEDICT reading', () {
    final index = DictionaryLoader.buildIndex([
      jsonEncode([
        [
          '说',
          'shuì',
          '',
          '',
          0,
          ['to persuade'],
        ],
      ]),
    ]);

    expect(index['说']?.reading, 'shuō');
    expect(index['说']?.glosses, contains('to speak'));
  });

  test('manual overrides can add missing biblical names', () {
    final index = DictionaryLoader.buildIndex(const <String>[]);

    expect(index['亚伯兰']?.reading, 'yàbólán');
    expect(index['亚伯兰']?.glosses, contains('Abram'));
  });

  test('manual overrides add biblical material terms', () {
    final index = DictionaryLoader.buildIndex(const <String>[]);

    expect(index['柏木']?.glosses, contains('cedar wood'));
    expect(index['香柏木']?.glosses, contains('cedar wood'));
    expect(index['牛膝草']?.glosses, contains('hyssop'));
    expect(index['朱红色线']?.glosses, contains('scarlet thread'));
  });
}
