import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dictionary_entry.dart';
import '../services/segmentation_service.dart';
import 'dictionary_loader.dart';

class DictionaryRepository {
  DictionaryRepository._();

  late final Map<String, DictionaryEntry> _index;
  bool get isLoaded => _index.isNotEmpty;

  static Future<DictionaryRepository> load() async {
    final repo = DictionaryRepository._();
    await repo._initialize();
    return repo;
  }

  Future<void> _initialize() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final termBankPaths = manifest
        .listAssets()
        .where((p) => p.contains('cedict_yomitan/term_bank_'))
        .toList();

    if (termBankPaths.isEmpty) {
      _index = {};
      return;
    }

    final jsonStrings = await Future.wait(
      termBankPaths.map((p) => rootBundle.loadString(p)),
    );

    _index = await compute(DictionaryLoader.buildIndex, jsonStrings);
  }

  DictionaryEntry? lookup(String term) => _index[term];

  int get entryCount => _index.length;

  SegmentationService get segmentationService => SegmentationService(_index);
}

final dictionaryRepositoryProvider =
    AsyncNotifierProvider<_DictionaryNotifier, DictionaryRepository>(
  _DictionaryNotifier.new,
);

class _DictionaryNotifier extends AsyncNotifier<DictionaryRepository> {
  @override
  Future<DictionaryRepository> build() => DictionaryRepository.load();
}

final segmentationServiceProvider = Provider<SegmentationService?>((ref) {
  final dictAsync = ref.watch(dictionaryRepositoryProvider);
  return dictAsync.valueOrNull?.segmentationService;
});
