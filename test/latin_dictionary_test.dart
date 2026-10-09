import 'dart:convert';
import 'dart:io';

import 'package:acquiro/data/latin_dictionary_loader.dart';
import 'package:acquiro/data/latin_dictionary_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  LatinDictionaryRepository repository(List<List<Object>> rows) =>
      LatinDictionaryRepository.fromIndex(
        LatinDictionaryLoader.buildIndex([jsonEncode(rows)]),
      );

  test('preserves alternative targets and skips broken redirects', () {
    final repo = repository([
      ['erat', '', 'non-lemma', '', 0, 'sum'],
      ['erat', '', 'non-lemma', '', 0, 'missing'],
      ['erat', '', 'non-lemma', '', 0, 'sum'],
      [
        'sum',
        '',
        'v',
        '',
        0,
        ['to be'],
      ],
    ]);
    expect(repo.lookup('erat')?.term, 'sum');
    expect(repo.lookupAll('erat').map((entry) => entry.term), ['sum']);
  });

  test('resolves chains and terminates cycles with valid alternatives', () {
    final repo = repository([
      ['a', '', 'non-lemma', '', 0, 'b'],
      ['b', '', 'non-lemma', '', 0, 'a'],
      ['b', '', 'non-lemma', '', 0, 'b'],
      ['b', '', 'non-lemma', '', 0, 'c'],
      [
        'c',
        '',
        'n',
        '',
        0,
        ['definition'],
      ],
    ]);
    expect(repo.lookup('a')?.term, 'c');
    expect(repo.lookup('unknown'), isNull);
    expect(repo.lookup(''), isNull);
  });

  test('keeps multiple analyses and prioritizes direct lemmas', () {
    final repo = repository([
      ['capite', '', 'non-lemma', '', 0, 'caput'],
      ['capite', '', 'non-lemma', '', 0, 'capiō'],
      [
        'caput',
        '',
        'n',
        '',
        0,
        ['head'],
      ],
      [
        'capiō',
        '',
        'v',
        '',
        0,
        ['take'],
      ],
    ]);
    expect(repo.lookupAll('CAPITE').map((entry) => entry.term), [
      'caput',
      'capiō',
    ]);
    expect(repo.lookup('capio')?.term, 'capiō');
  });

  test('bundled Vulgate forms resolve and segmentation preserves text', () {
    final paths =
        Directory('assets/data/latin_yomitan')
            .listSync()
            .whereType<File>()
            .where((file) => file.path.contains('term_bank_'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    final repo = LatinDictionaryRepository.fromIndex(
      LatinDictionaryLoader.buildIndex(
        paths.map((file) => file.readAsStringSync()).toList(),
      ),
    );
    for (final word in [
      'eum',
      'quae',
      'domino',
      'erat',
      'erit',
      'fecit',
      'diebus',
    ]) {
      expect(repo.lookup(word), isNotNull, reason: word);
    }
    expect(repo.lookupAll('erat').any((entry) => entry.term == 'sum'), isTrue);
    const text = '  Erat, dominus; eum.\n';
    final segments = repo.segmentationService.segment(text);
    expect(segments.map((segment) => segment.text).join(), text);
    expect(
      segments
          .where((segment) => !segment.isPunctuation)
          .every((segment) => segment.entry != null),
      isTrue,
    );
  });
}
