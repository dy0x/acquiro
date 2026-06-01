class ReaderBookmark {
  final String bookAbbr;
  final int chapter;
  final int verse;

  const ReaderBookmark({
    required this.bookAbbr,
    required this.chapter,
    required this.verse,
  });

  String get key => '$bookAbbr.$chapter:$verse';

  Map<String, Object> toJson() => {
    'bookAbbr': bookAbbr,
    'chapter': chapter,
    'verse': verse,
  };

  static ReaderBookmark? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final bookAbbr = raw['bookAbbr'];
    final chapter = raw['chapter'];
    final verse = raw['verse'];
    if (bookAbbr is! String || bookAbbr.isEmpty) return null;
    if (chapter is! num || verse is! num) return null;
    return ReaderBookmark(
      bookAbbr: bookAbbr,
      chapter: chapter.toInt(),
      verse: verse.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReaderBookmark &&
          bookAbbr == other.bookAbbr &&
          chapter == other.chapter &&
          verse == other.verse;

  @override
  int get hashCode => Object.hash(bookAbbr, chapter, verse);
}
