import '../models/verse.dart';
import 'bible_repository.dart';

enum SearchScope { target, english, both }

class SearchResultGroup {
  final String bookAbbr;
  final int chapter;
  final int verse;
  final Verse? targetVerse;
  final Verse? englishVerse;

  const SearchResultGroup({
    required this.bookAbbr,
    required this.chapter,
    required this.verse,
    this.targetVerse,
    this.englishVerse,
  });

  String get verseRef => '$bookAbbr.$chapter:$verse';

  SearchResultGroup copyWith({Verse? targetVerse, Verse? englishVerse}) {
    return SearchResultGroup(
      bookAbbr: bookAbbr,
      chapter: chapter,
      verse: verse,
      targetVerse: targetVerse ?? this.targetVerse,
      englishVerse: englishVerse ?? this.englishVerse,
    );
  }
}

List<SearchResultGroup> buildSearchResultGroups({
  required BibleRepository bible,
  required String query,
  required BibleLanguage targetLanguage,
  required BibleLanguage englishLanguage,
  required SearchScope scope,
}) {
  if (query.isEmpty) return const [];
  final targetResults = scope == SearchScope.target || scope == SearchScope.both
      ? bible.search(query, targetLanguage)
      : const <Verse>[];
  final englishResults =
      scope == SearchScope.english || scope == SearchScope.both
      ? bible.search(query, englishLanguage)
      : const <Verse>[];
  return groupSearchResults(
    targetResults: targetResults,
    englishResults: englishResults,
  );
}

List<SearchResultGroup> groupSearchResults({
  required List<Verse> targetResults,
  required List<Verse> englishResults,
}) {
  final grouped = <String, SearchResultGroup>{};

  void mergeVerse(Verse verse, {required bool isTarget}) {
    final key = '${verse.bookAbbr}.${verse.chapter}:${verse.verse}';
    final existing = grouped[key];
    if (existing == null) {
      grouped[key] = SearchResultGroup(
        bookAbbr: verse.bookAbbr,
        chapter: verse.chapter,
        verse: verse.verse,
        targetVerse: isTarget ? verse : null,
        englishVerse: isTarget ? null : verse,
      );
      return;
    }
    grouped[key] = existing.copyWith(
      targetVerse: isTarget ? verse : existing.targetVerse,
      englishVerse: isTarget ? existing.englishVerse : verse,
    );
  }

  for (final verse in targetResults) {
    mergeVerse(verse, isTarget: true);
  }

  for (final verse in englishResults) {
    mergeVerse(verse, isTarget: false);
  }

  return grouped.values.toList();
}
