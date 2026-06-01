import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:convert';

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
    final assetPaths = manifest.listAssets().toList()..sort();
    final cedictAssetPaths = assetPaths
        .where((p) => p.contains('cedict_yomitan/'))
        .toList();
    final termBankPaths = cedictAssetPaths
        .where((p) => p.contains('cedict_yomitan/term_bank_'))
        .toList();

    if (termBankPaths.isEmpty) {
      _index = {};
      return;
    }

    final termJsonStrings = await Future.wait(
      termBankPaths.map((p) => rootBundle.loadString(p)),
    );
    final metaPayloads = await _loadFrequencyMetaPayloads(assetPaths);

    _index = await compute(DictionaryLoader.buildIndex, {
      'terms': termJsonStrings,
      'meta': metaPayloads,
    });
  }

  Future<List<Map<String, String>>> _loadFrequencyMetaPayloads(
    List<String> assetPaths,
  ) async {
    final metaBankPaths = assetPaths
        .where((p) => p.contains('term_meta_bank_'))
        .toList();
    if (metaBankPaths.isEmpty) return const [];

    final groupedPaths = <String, List<String>>{};
    for (final path in metaBankPaths) {
      groupedPaths.putIfAbsent(_parentDir(path), () => []).add(path);
    }

    final payloads = <Map<String, String>>[];
    for (final entry in groupedPaths.entries) {
      entry.value.sort();
      final source = await _loadDictionaryTitle(entry.key);
      final jsonStrings = await Future.wait(
        entry.value.map((p) => rootBundle.loadString(p)),
      );
      for (final json in jsonStrings) {
        payloads.add({'source': source, 'json': json});
      }
    }

    return payloads;
  }

  Future<String> _loadDictionaryTitle(String dirPath) async {
    final indexPath = '$dirPath/index.json';
    try {
      final raw = await rootBundle.loadString(indexPath);
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final title = decoded['title'];
        if (title is String && title.trim().isNotEmpty) {
          return title.trim();
        }
      }
    } catch (_) {}

    return _labelFromDir(dirPath);
  }

  String _parentDir(String path) {
    final slashIndex = path.lastIndexOf('/');
    return slashIndex == -1 ? path : path.substring(0, slashIndex);
  }

  String _labelFromDir(String dirPath) {
    final normalized = dirPath.endsWith('/')
        ? dirPath.substring(0, dirPath.length - 1)
        : dirPath;
    final slashIndex = normalized.lastIndexOf('/');
    return slashIndex == -1 ? normalized : normalized.substring(slashIndex + 1);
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
