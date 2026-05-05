import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/book.dart';
import '../models/verse.dart';
import 'bible_parser.dart';
import 'kjv_parser.dart';
import 'vulgate_parser.dart';

enum BibleLanguage { chinese, english, latin }

class BibleRepository {
  BibleRepository._();

  late final List<Book> chineseBooks;
  late final List<Book> englishBooks;
  late final List<Book> latinBooks;
  late final Map<String, Book> _chineseByAbbr;
  late final Map<String, Book> _englishByAbbr;
  late final Map<String, Book> _latinByAbbr;

  static Future<BibleRepository> load() async {
    final repo = BibleRepository._();
    await repo._initialize();
    return repo;
  }

  Future<void> _initialize() async {
    final results = await Future.wait([
      rootBundle.loadString('assets/data/CUVS.txt'),
      rootBundle.loadString('assets/data/kjv.txt'),
      rootBundle.loadString('assets/data/vulgate.txt'),
    ]);

    final verseMapResults = await Future.wait([
      compute(BibleParser.parse, results[0]),
      compute(KjvParser.parse, results[1]),
      compute(VulgateParser.parse, results[2]),
    ]);

    chineseBooks = _assembleBooks(verseMapResults[0]);
    englishBooks = _assembleBooks(verseMapResults[1]);
    latinBooks = _assembleBooks(verseMapResults[2]);
    _chineseByAbbr = {for (final b in chineseBooks) b.abbreviation: b};
    _englishByAbbr = {for (final b in englishBooks) b.abbreviation: b};
    _latinByAbbr = {for (final b in latinBooks) b.abbreviation: b};
  }

  List<Book> books(BibleLanguage lang) => switch (lang) {
        BibleLanguage.chinese => chineseBooks,
        BibleLanguage.english => englishBooks,
        BibleLanguage.latin => latinBooks,
      };

  Book? bookByAbbr(String abbr, BibleLanguage lang) => switch (lang) {
        BibleLanguage.chinese => _chineseByAbbr[abbr],
        BibleLanguage.english => _englishByAbbr[abbr],
        BibleLanguage.latin => _latinByAbbr[abbr],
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
    final meta = kBookMetadata.firstWhere(
      (m) => m.abbr == abbr,
      orElse: () => (abbr: '', zh: '', en: '', isOT: true),
    );
    return meta.isOT;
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
        chapters: chapters,
      );
    }).toList();
  }
}

final bibleRepositoryProvider = AsyncNotifierProvider<_BibleNotifier, BibleRepository>(
  _BibleNotifier.new,
);

class _BibleNotifier extends AsyncNotifier<BibleRepository> {
  @override
  Future<BibleRepository> build() => BibleRepository.load();
}

final languageProvider = StateProvider<BibleLanguage>((ref) => BibleLanguage.chinese);
