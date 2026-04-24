import 'dart:io';

import 'package:acquiro/data/dictionary_loader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {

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
    expect(entry.reading.contains('造') || entry.reading.contains('à') || entry.reading.contains('4'),
        isTrue,
        reason: 'Reading should contain tone info: ${entry.reading}');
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
    expect(entry!.glosses.any((g) => g.toLowerCase().contains('god') || g.toLowerCase().contains('spirit')),
        isTrue,
        reason: 'Expected a god/spirit gloss, got: ${entry.glosses}');
  });
}
