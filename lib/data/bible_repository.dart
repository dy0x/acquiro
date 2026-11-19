import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/book.dart';
import '../models/verse.dart';
import 'bible_parser.dart';
import 'preferences.dart';
import 'kjv_parser.dart';
import 'vulgate_parser.dart';
import 'vpl_parser.dart';
import 'bsb_parser.dart';
import 'search_text.dart';

enum BibleLanguage {
  chinese,
  englishKjv,
  englishBsb,
  englishAsv,
  englishDouayRheims,
  latin,
  greek,
}

class BibleRepository {
  BibleRepository._();

  final Map<BibleLanguage, List<Book>> _booksByLanguage = {};
  final Map<BibleLanguage, Map<String, Book>> _abbrIndexByLanguage = {};

  static Future<BibleRepository> load({
    required Set<BibleLanguage> languages,
  }) async {
    final repo = BibleRepository._();
    await repo._initialize(languages);
    return repo;
  }

  Future<void> _initialize(Set<BibleLanguage> languages) async {
    await Future.wait(languages.map(_loadLanguage));
  }

  Future<void> _loadLanguage(BibleLanguage lang) async {
    if (_booksByLanguage.containsKey(lang)) return;

    switch (lang) {
      case BibleLanguage.chinese:
        final raw = await rootBundle.loadString('assets/data/CUVS.txt');
        final verseMap = await compute(BibleParser.parse, raw);
        _storeLanguage(lang, _assembleBooks(verseMap));
      case BibleLanguage.englishKjv:
        final raw = await rootBundle.loadString('assets/data/kjv.txt');
        final verseMap = await compute(KjvParser.parse, raw);
        _storeLanguage(lang, _assembleBooks(verseMap));
      case BibleLanguage.englishBsb:
        final raw = await rootBundle.loadString('assets/data/bsb.txt');
        final verseMap = await compute(BsbParser.parse, raw);
        _storeLanguage(lang, _assembleBooks(verseMap));
      case BibleLanguage.englishAsv:
        final raw = await rootBundle.loadString('assets/data/eng-asv_vpl.txt');
        final verseMap = await compute(VplParser.parse, raw);
        _storeLanguage(lang, _assembleBooks(verseMap));
      case BibleLanguage.englishDouayRheims:
        final raw = await rootBundle.loadString('assets/data/engDRA_vpl.txt');
        final verseMap = await compute(VplParser.parse, raw);
        _storeLanguage(lang, _assembleBooks(verseMap));
      case BibleLanguage.latin:
        final raw = await rootBundle.loadString('assets/data/vulgate.txt');
        final verseMap = await compute(VulgateParser.parse, raw);
        _storeLanguage(lang, _assembleBooks(verseMap));
      case BibleLanguage.greek:
        final results = await Future.wait([
          rootBundle.loadString('assets/data/grcmt_vpl.txt'),
          rootBundle.loadString('assets/data/grcbrent_vpl.txt'),
        ]);
        final verseMaps = await Future.wait([
          compute(VplParser.parse, results[0]),
          compute(VplParser.parse, results[1]),
        ]);
        _storeLanguage(
          lang,
          _assembleGreekBooks(
            oldTestamentMap: verseMaps[1],
            newTestamentMap: verseMaps[0],
          ),
        );
    }
  }

  void _storeLanguage(BibleLanguage lang, List<Book> books) {
    _booksByLanguage[lang] = books;
    _abbrIndexByLanguage[lang] = {
      for (final book in books) book.abbreviation: book,
    };
  }

  List<Book> books(BibleLanguage lang) => _booksByLanguage[lang] ?? const [];

  Book? bookByAbbr(String abbr, BibleLanguage lang) =>
      _abbrIndexByLanguage[lang]?[abbr];

  /// Linear scan — fast enough for 31k verses on the main isolate.
  List<Verse> search(String query, BibleLanguage lang) {
    if (query.isEmpty) return [];
    final q = foldSearchText(query);
    final out = <Verse>[];
    for (final book in books(lang)) {
      for (final chapter in book.chapters) {
        for (final verse in chapter) {
          if (foldSearchText(verse.text).contains(q)) {
            out.add(verse);
            if (out.length >= 300) return out;
          }
        }
      }
    }
    return out;
  }

  List<Book> oldTestament(BibleLanguage lang) =>
      books(lang).where((b) => _isOT(b.abbreviation)).toList();

  List<Book> newTestament(BibleLanguage lang) =>
      books(lang).where((b) => !_isOT(b.abbreviation)).toList();

  static bool _isOT(String abbr) {
    return bookMetaForAbbr(abbr).isOT;
  }

  static List<Book> _assembleBooks(Map<String, List<Verse>> verseMap) {
    return kBookMetadata.map((meta) {
      final verses = verseMap[meta.abbr] ?? [];
      final chapterMap = <int, List<Verse>>{};
      for (final v in verses) {
        chapterMap.putIfAbsent(v.chapter, () => []).add(v);
      }
      final sortedChapters = chapterMap.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final chapters = sortedChapters.map((e) {
        return e.value..sort((a, b) => a.verse.compareTo(b.verse));
      }).toList();

      return Book(
        abbreviation: meta.abbr,
        chineseName: meta.zh,
        englishName: meta.en,
        latinName: meta.la,
        greekName: meta.grc,
        group: meta.group,
        chapters: chapters,
      );
    }).toList();
  }

  static List<Book> _assembleGreekBooks({
    required Map<String, List<Verse>> oldTestamentMap,
    required Map<String, List<Verse>> newTestamentMap,
  }) {
    return kBookMetadata.map((meta) {
      final verses = meta.isOT
          ? (oldTestamentMap[meta.abbr] ?? const <Verse>[])
          : (newTestamentMap[meta.abbr] ?? const <Verse>[]);
      final chapterMap = <int, List<Verse>>{};
      for (final v in verses) {
        chapterMap.putIfAbsent(v.chapter, () => []).add(v);
      }
      final sortedChapters = chapterMap.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final chapters = sortedChapters.map((e) {
        return e.value..sort((a, b) => a.verse.compareTo(b.verse));
      }).toList();

      return Book(
        abbreviation: meta.abbr,
        chineseName: meta.zh,
        englishName: meta.en,
        latinName: meta.la,
        greekName: meta.grc,
        group: meta.group,
        chapters: chapters,
      );
    }).toList();
  }
}

final bibleRepositoryProvider =
    AsyncNotifierProvider<BibleNotifier, BibleRepository>(BibleNotifier.new);

class BibleNotifier extends AsyncNotifier<BibleRepository> {
  @override
  Future<BibleRepository> build() {
    final targetLang = ref.watch(targetLanguageProvider);
    final nativeLang = ref.watch(nativeLanguageProvider);
    final versions = ref.watch(englishBibleVersionsProvider);
    return BibleRepository.load(
      languages: {
        targetLang.bibleLanguage,
        for (final version in versions)
          ?nativeLang.localBibleLanguageFor(version),
      },
    );
  }
}

final languageProvider = StateProvider<BibleLanguage>(
  (ref) => BibleLanguage.chinese,
);
