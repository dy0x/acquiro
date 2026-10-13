import 'dart:convert';
import 'dart:io';

import 'package:acquiro/data/dictionary_loader.dart';
import 'package:acquiro/data/dictionary_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
