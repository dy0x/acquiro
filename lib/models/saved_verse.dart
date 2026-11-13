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

  Map<String, Object> toJson() => {
    'bookAbbr': bookAbbr,
    'chapter': chapter,
    'verse': verse,
    'text': text,
  };

  static SavedVerse? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final book = value['bookAbbr'];
    final chapter = value['chapter'];
    final verse = value['verse'];
    final text = value['text'];
    if (book is! String ||
        book.isEmpty ||
        chapter is! int ||
        chapter < 1 ||
        verse is! int ||
        verse < 1 ||
        text is! String) {
      return null;
    }
    return SavedVerse(
      bookAbbr: book,
      chapter: chapter,
      verse: verse,
      text: text,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SavedVerse &&
      other.bookAbbr == bookAbbr &&
      other.chapter == chapter &&
      other.verse == verse;

  @override
  int get hashCode => Object.hash(bookAbbr, chapter, verse);
}
