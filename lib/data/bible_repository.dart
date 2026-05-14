import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/book.dart';
import '../models/verse.dart';
import 'bible_parser.dart';
import 'kjv_parser.dart';
import 'vulgate_parser.dart';
import 'vpl_parser.dart';

enum BibleLanguage {
  chinese,
  englishKjv,
  englishAsv,
  englishDouayRheims,
  latin,
  greek,
}

class BibleRepository {
  BibleRepository._();

  late final List<Book> chineseBooks;
  late final List<Book> englishKjvBooks;
  late final List<Book> englishAsvBooks;
  late final List<Book> englishDouayRheimsBooks;
  late final List<Book> latinBooks;
  late final List<Book> greekBooks;
  late final Map<String, Book> _chineseByAbbr;
  late final Map<String, Book> _englishKjvByAbbr;
  late final Map<String, Book> _englishAsvByAbbr;
  late final Map<String, Book> _englishDouayRheimsByAbbr;
  late final Map<String, Book> _latinByAbbr;
  late final Map<String, Book> _greekByAbbr;

  static Future<BibleRepository> load() async {
    final repo = BibleRepository._();
    await repo._initialize();
    return repo;
  }

  Future<void> _initialize() async {
    final results = await Future.wait([
      rootBundle.loadString('assets/data/CUVS.txt'),
      rootBundle.loadString('assets/data/kjv.txt'),
      rootBundle.loadString('assets/data/eng-asv_vpl.txt'),
      rootBundle.loadString('assets/data/engDRA_vpl.txt'),
      rootBundle.loadString('assets/data/vulgate.txt'),
      rootBundle.loadString('assets/data/grcmt_vpl.txt'),
      rootBundle.loadString('assets/data/grcbrent_vpl.txt'),
    ]);

    final verseMapResults = await Future.wait([
      compute(BibleParser.parse, results[0]),
      compute(KjvParser.parse, results[1]),
      compute(VplParser.parse, results[2]),
      compute(VplParser.parse, results[3]),
      compute(VulgateParser.parse, results[4]),
      compute(VplParser.parse, results[5]),
      compute(VplParser.parse, results[6]),
    ]);

    chineseBooks = _assembleBooks(verseMapResults[0]);
    englishKjvBooks = _assembleBooks(verseMapResults[1]);
    englishAsvBooks = _assembleBooks(verseMapResults[2]);
    englishDouayRheimsBooks = _assembleBooks(verseMapResults[3]);
    latinBooks = _assembleBooks(verseMapResults[4]);
    greekBooks = _assembleGreekBooks(
      oldTestamentMap: verseMapResults[6],
      newTestamentMap: verseMapResults[5],
    );
    _chineseByAbbr = {for (final b in chineseBooks) b.abbreviation: b};
    _englishKjvByAbbr = {for (final b in englishKjvBooks) b.abbreviation: b};
    _englishAsvByAbbr = {for (final b in englishAsvBooks) b.abbreviation: b};
    _englishDouayRheimsByAbbr = {
      for (final b in englishDouayRheimsBooks) b.abbreviation: b,
    };
    _latinByAbbr = {for (final b in latinBooks) b.abbreviation: b};
    _greekByAbbr = {for (final b in greekBooks) b.abbreviation: b};
  }

  List<Book> books(BibleLanguage lang) => switch (lang) {
    BibleLanguage.chinese => chineseBooks,
    BibleLanguage.englishKjv => englishKjvBooks,
    BibleLanguage.englishAsv => englishAsvBooks,
    BibleLanguage.englishDouayRheims => englishDouayRheimsBooks,
    BibleLanguage.latin => latinBooks,
    BibleLanguage.greek => greekBooks,
  };

  Book? bookByAbbr(String abbr, BibleLanguage lang) => switch (lang) {
    BibleLanguage.chinese => _chineseByAbbr[abbr],
    BibleLanguage.englishKjv => _englishKjvByAbbr[abbr],
    BibleLanguage.englishAsv => _englishAsvByAbbr[abbr],
    BibleLanguage.englishDouayRheims => _englishDouayRheimsByAbbr[abbr],
    BibleLanguage.latin => _latinByAbbr[abbr],
    BibleLanguage.greek => _greekByAbbr[abbr],
  };

  /// Linear scan — fast enough for 31k verses on the main isolate.
  List<Verse> search(String query, BibleLanguage lang) {
    if (query.isEmpty) return [];
    final q = query.toLowerCase();
    final out = <Verse>[];
    for (final book in books(lang)) {
      for (final chapter in book.chapters) {
        for (final verse in chapter) {
          if (verse.text.toLowerCase().contains(q)) {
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
    AsyncNotifierProvider<_BibleNotifier, BibleRepository>(_BibleNotifier.new);

class _BibleNotifier extends AsyncNotifier<BibleRepository> {
  @override
  Future<BibleRepository> build() => BibleRepository.load();
}

final languageProvider = StateProvider<BibleLanguage>(
  (ref) => BibleLanguage.chinese,
);
