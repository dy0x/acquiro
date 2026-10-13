import 'package:flutter_test/flutter_test.dart';
import 'package:acquiro/data/greek_dictionary_repository.dart';
import 'package:acquiro/data/greek_normalization.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Greek lookup normalizes accents, combining marks and final sigma', () {
    expect(normalizeGreek('Θεός'), 'θεοσ');
    expect(normalizeGreek('θεός'), 'θεοσ');
    expect(normalizeGreek('Ἐν'), 'εν');
  });

  test('bundled Greek dictionaries resolve accented OT and NT words', () async {
    final repository = await GreekDictionaryRepository.load();
    for (final isOT in [true, false]) {
      final entry = repository.lookup('θεός', isOldTestament: isOT);
      expect(entry, isNotNull);
      expect(entry!.glosses.first.toLowerCase(), contains('god'));
    }
    expect(
      repository.lookup('λόγον', isOldTestament: false)!.glosses.first,
      'word',
    );
    expect(repository.lookup('Κύπρον', isOldTestament: false)!.term, 'Κύπρος');
    final segments = repository.segmentationService.segment(
      'Ἐν ἀρχῇ ἦν ὁ λόγος.',
      isOldTestament: false,
    );
    expect(segments.where((s) => s.entry != null).length, 5);
    expect(segments.map((s) => s.text).join(), 'Ἐν ἀρχῇ ἦν ὁ λόγος.');
    expect(repository.lookup('zzzz', isOldTestament: false), isNull);
  });
}
