import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dictionary_entry.dart';
import '../services/segmentation_service.dart';
import 'latin_dictionary_loader.dart';

class LatinDictionaryRepository {
  LatinDictionaryRepository._();

  late final Map<String, DictionaryEntry> _lemmas;
  late final Map<String, String> _redirects;

  static Future<LatinDictionaryRepository> load() async {
    final repo = LatinDictionaryRepository._();
    await repo._initialize();
    return repo;
  }

  Future<void> _initialize() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final paths = manifest
        .listAssets()
        .where((p) => p.contains('latin_yomitan/term_bank_'))
        .toList();

    if (paths.isEmpty) {
      _lemmas = {};
      _redirects = {};
      return;
    }

    final jsonStrings = await Future.wait(paths.map((p) => rootBundle.loadString(p)));
    final index = await compute(LatinDictionaryLoader.buildIndex, jsonStrings);
    _lemmas = index.lemmas;
    _redirects = index.redirects;
  }

  DictionaryEntry? lookup(String word) {
    if (word.isEmpty) return null;
    final lower = word.toLowerCase();
    // 1. Direct lemma lookup (exact, lowercase, and de-macronized variants are all indexed)
    final direct = _lemmas[lower] ?? _lemmas[word];
    if (direct != null) return direct;
    // 2. Redirect via inflected form lookup
    final lemmaName = _redirects[lower];
    if (lemmaName == null) return null;
    return _lemmas[lemmaName] ??
        _lemmas[lemmaName.toLowerCase()] ??
        _lemmas[_stripMacrons(lemmaName)] ??
        _lemmas[_stripMacrons(lemmaName.toLowerCase())];
  }

  LatinSegmentationService get segmentationService => LatinSegmentationService(this);

  static String _stripMacrons(String s) => s
      .replaceAll('ā', 'a').replaceAll('ē', 'e')
      .replaceAll('ī', 'i').replaceAll('ō', 'o').replaceAll('ū', 'u')
      .replaceAll('Ā', 'A').replaceAll('Ē', 'E')
      .replaceAll('Ī', 'I').replaceAll('Ō', 'O').replaceAll('Ū', 'U');
}

// ── Latin word segmenter ─────────────────────────────────────────────────────

class LatinSegmentationService {
  final LatinDictionaryRepository _repo;

  static final _trim = RegExp(r'^[^a-zA-Z]+|[^a-zA-Z]+$');

  LatinSegmentationService(this._repo);

  List<Segment> segment(String text) {
    final segments = <Segment>[];
    int pos = 0;

    for (final m in RegExp(r'\S+').allMatches(text)) {
      if (m.start > pos) {
        segments.add(Segment(text: text.substring(pos, m.start), isPunctuation: true));
      }
      final word = m[0]!;
      final cleaned = word.replaceAll(_trim, '');
      DictionaryEntry? entry;
      if (cleaned.isNotEmpty) {
        entry = _repo.lookup(cleaned) ?? _lookupEnclitic(cleaned);
      }
      segments.add(Segment(text: word, entry: entry));
      pos = m.end;
    }

    if (pos < text.length) {
      segments.add(Segment(text: text.substring(pos), isPunctuation: true));
    }

    return segments;
  }

  // Strips Latin enclitics (-que, -ve, -ne) and retries lookup.
  DictionaryEntry? _lookupEnclitic(String word) {
    final lower = word.toLowerCase();
    for (final enc in const ['que', 've', 'ne']) {
      if (lower.length > enc.length + 2 && lower.endsWith(enc)) {
        final stem = word.substring(0, word.length - enc.length);
        final entry = _repo.lookup(stem);
        if (entry != null) return entry;
      }
    }
    return null;
  }
}

// ── Providers ────────────────────────────────────────────────────────────────

final latinDictionaryRepositoryProvider =
    AsyncNotifierProvider<_LatinDictionaryNotifier, LatinDictionaryRepository>(
  _LatinDictionaryNotifier.new,
);

class _LatinDictionaryNotifier extends AsyncNotifier<LatinDictionaryRepository> {
  @override
  Future<LatinDictionaryRepository> build() => LatinDictionaryRepository.load();
}

final latinSegmentationServiceProvider = Provider<LatinSegmentationService?>((ref) {
  final dictAsync = ref.watch(latinDictionaryRepositoryProvider);
  return dictAsync.valueOrNull?.segmentationService;
});
