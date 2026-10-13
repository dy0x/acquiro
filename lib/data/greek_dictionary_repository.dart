import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dictionary_entry.dart';
import '../services/segmentation_service.dart';
import 'greek_dictionary_loader.dart';
import 'greek_normalization.dart';

class GreekDictionaryRepository {
  GreekDictionaryRepository._();

  late final Map<String, DictionaryEntry> _stepIndex;
  late final Map<String, DictionaryEntry> _oldTestamentIndex;
  late final Map<String, DictionaryEntry> _newTestamentIndex;

  static Future<GreekDictionaryRepository> load() async {
    final repo = GreekDictionaryRepository._();
    await repo._initialize();
    return repo;
  }

  Future<void> _initialize() async {
    final stepJsonString = await rootBundle.loadString(
      'assets/data/greek_step_dictionary.json',
    );
    _stepIndex = await compute(
      GreekDictionaryLoader.buildIndex,
      stepJsonString,
    );
    final ntJsonString = await rootBundle.loadString(
      'assets/data/greek_nt_dictionary.json',
    );
    final otJsonString = await rootBundle.loadString(
      'assets/data/greek_ot_dictionary.json',
    );
    final results = await Future.wait([
      compute(GreekDictionaryLoader.buildIndex, otJsonString),
      compute(GreekDictionaryLoader.buildIndex, ntJsonString),
    ]);
    _oldTestamentIndex = results[0];
    _newTestamentIndex = results[1];
  }

  DictionaryEntry? lookup(String word, {required bool isOldTestament}) {
    if (word.isEmpty) return null;
    final index = isOldTestament ? _oldTestamentIndex : _newTestamentIndex;
    final normalized = _normalize(word);
    final fallback = index[normalized];
    return _stepIndex[normalized] ??
        (fallback == null ? null : _stepIndex[_normalize(fallback.term)]) ??
        fallback;
  }

  GreekSegmentationService get segmentationService =>
      GreekSegmentationService(this);

  static String normalizeStatic(String input) => _normalize(input);

  static String _normalize(String input) => normalizeGreek(input);
}

class GreekSegmentationService {
  GreekSegmentationService(this._repo);

  final GreekDictionaryRepository _repo;
  static final _trim = RegExp(r"^[^A-Za-zΑ-ωἀ-῾]+|[^A-Za-zΑ-ωἀ-῾]+$");

  List<Segment> segment(String text, {required bool isOldTestament}) {
    final segments = <Segment>[];
    int pos = 0;

    for (final m in RegExp(r'\S+').allMatches(text)) {
      if (m.start > pos) {
        segments.add(
          Segment(text: text.substring(pos, m.start), isPunctuation: true),
        );
      }
      final token = m[0]!;
      final cleaned = token.replaceAll(_trim, '');
      final entry = cleaned.isEmpty
          ? null
          : _repo.lookup(cleaned, isOldTestament: isOldTestament);
      segments.add(Segment(text: token, entry: entry));
      pos = m.end;
    }

    if (pos < text.length) {
      segments.add(Segment(text: text.substring(pos), isPunctuation: true));
    }

    return segments;
  }
}

final greekDictionaryRepositoryProvider =
    AsyncNotifierProvider<_GreekDictionaryNotifier, GreekDictionaryRepository>(
      _GreekDictionaryNotifier.new,
    );

class _GreekDictionaryNotifier
    extends AsyncNotifier<GreekDictionaryRepository> {
  @override
  Future<GreekDictionaryRepository> build() => GreekDictionaryRepository.load();
}

final greekSegmentationServiceProvider = Provider<GreekSegmentationService?>((
  ref,
) {
  final dictAsync = ref.watch(greekDictionaryRepositoryProvider);
  return dictAsync.valueOrNull?.segmentationService;
});
