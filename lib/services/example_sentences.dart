class ExampleSentence {
  final String source;
  final String english;

  const ExampleSentence({required this.source, required this.english});
}

List<ExampleSentence> parseExampleSentences(
  String text, {
  String? selectedWord,
}) {
  final pairs = <ExampleSentence>[];
  String? source;
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('Source:')) {
      source = line.substring(7).trim();
    } else if (line.startsWith('English:') && source != null) {
      final english = line.substring(8).trim();
      final normalized = source.replaceAll(RegExp(r'[\s。，！？.!?]'), '');
      final selected = selectedWord?.replaceAll(RegExp(r'[\s。，！？.!?]'), '');
      if (source.isNotEmpty &&
          english.isNotEmpty &&
          (selected == null || normalized != selected) &&
          !pairs.any((pair) => pair.source == source)) {
        pairs.add(ExampleSentence(source: source, english: english));
        if (pairs.length == 3) break;
      }
      source = null;
    }
  }
  return pairs;
}
