import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dictionary_entry.dart';
import '../services/segmentation_service.dart';
import 'greek_dictionary_loader.dart';

class GreekDictionaryRepository {
  GreekDictionaryRepository._();

  late final Map<String, DictionaryEntry> _index;

  static Future<GreekDictionaryRepository> load() async {
    final repo = GreekDictionaryRepository._();
    await repo._initialize();
    return repo;
  }

  Future<void> _initialize() async {
    try {
      final jsonString = await rootBundle.loadString(
        'assets/data/greek_nt_dictionary.json',
      );
      _index = await compute(GreekDictionaryLoader.buildIndex, jsonString);
    } catch (_) {
      _index = {};
    }
  }

  DictionaryEntry? lookup(String word) {
    if (word.isEmpty) return null;
    return _index[_normalize(word)] ?? _index[word];
  }

  GreekSegmentationService get segmentationService =>
      GreekSegmentationService(this);

  static String normalizeStatic(String input) => _normalize(input);

  static String _normalize(String input) =>
      input.trim().toLowerCase().replaceAll('ς', 'σ');
}

class GreekSegmentationService {
  GreekSegmentationService(this._repo);

  final GreekDictionaryRepository _repo;
  static final _trim = RegExp(r"^[^A-Za-zΑ-ωἀ-῾]+|[^A-Za-zΑ-ωἀ-῾]+$");

  List<Segment> segment(String text) {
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
      final entry = cleaned.isEmpty ? null : _repo.lookup(cleaned);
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
