class SavedVerse {
  final String bookAbbr;
  final int chapter;
  final int verse;
  final String text;

  const SavedVerse({
    required this.bookAbbr,
    required this.chapter,
    required this.verse,
    required this.text,
  });

  @override
  bool operator ==(Object other) =>
      other is SavedVerse &&
      other.bookAbbr == bookAbbr &&
      other.chapter == chapter &&
      other.verse == verse;

  @override
  int get hashCode => Object.hash(bookAbbr, chapter, verse);
}
