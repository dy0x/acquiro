import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dictionary_entry.dart';
import '../services/segmentation_service.dart';
import 'latin_dictionary_loader.dart';

class LatinDictionaryRepository {
  LatinDictionaryRepository._();

  late final Map<String, DictionaryEntry> _lemmas;
  late final Map<String, List<String>> _redirects;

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

    final jsonStrings = await Future.wait(
      paths.map((p) => rootBundle.loadString(p)),
    );
    final index = await compute(LatinDictionaryLoader.buildIndex, jsonStrings);
    _lemmas = index.lemmas;
    _redirects = index.redirects;
  }

  LatinDictionaryRepository.fromIndex(LatinIndex index)
    : _lemmas = index.lemmas,
      _redirects = index.redirects;

  DictionaryEntry? lookup(String word) {
    final entries = lookupAll(word);
    return entries.isEmpty ? null : entries.first;
  }

  List<DictionaryEntry> lookupAll(String word) {
    if (word.isEmpty) return const [];
    final entries = <DictionaryEntry>[];
    final seenTerms = <String>{};
    final visited = <String>{};
    final pending = <String>[word];
    for (var i = 0; i < pending.length; i++) {
      final current = pending[i];
      if (!visited.add(current)) continue;
      final keys = <String>{
        current,
        current.toLowerCase(),
        _stripMacrons(current),
        _stripMacrons(current.toLowerCase()),
      };
      for (final key in keys) {
        final entry = _lemmas[key];
        if (entry != null && seenTerms.add(entry.term)) entries.add(entry);
        pending.addAll(_redirects[key] ?? const []);
      }
    }
    return entries;
  }

  LatinSegmentationService get segmentationService =>
      LatinSegmentationService(this);

  static String _stripMacrons(String s) => s
      .replaceAll('ā', 'a')
      .replaceAll('ē', 'e')
      .replaceAll('ī', 'i')
      .replaceAll('ō', 'o')
      .replaceAll('ū', 'u')
      .replaceAll('Ā', 'A')
      .replaceAll('Ē', 'E')
      .replaceAll('Ī', 'I')
      .replaceAll('Ō', 'O')
      .replaceAll('Ū', 'U');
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
        segments.add(
          Segment(text: text.substring(pos, m.start), isPunctuation: true),
        );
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

class _LatinDictionaryNotifier
    extends AsyncNotifier<LatinDictionaryRepository> {
  @override
  Future<LatinDictionaryRepository> build() => LatinDictionaryRepository.load();
}

final latinSegmentationServiceProvider = Provider<LatinSegmentationService?>((
  ref,
) {
  final dictAsync = ref.watch(latinDictionaryRepositoryProvider);
  return dictAsync.valueOrNull?.segmentationService;
});
