final _singleQuotes = RegExp('[‘’ʼ]');
final _doubleQuotes = RegExp('[“”]');

/// Lowercases [text] and folds curly quotes to straight ones, so a typed
/// "Jacob's" finds the Bibles' "Jacob’s". Each character maps to one
/// character, so indexes into the folded text are valid in [text].
String foldSearchText(String text) => text
    .toLowerCase()
    .replaceAll(_singleQuotes, "'")
    .replaceAll(_doubleQuotes, '"');
