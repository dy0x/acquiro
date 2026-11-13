Map<String, String> parseLabeledAiSections(String text, List<String> labels) {
  final names = labels.map(RegExp.escape).join('|');
  final pattern = RegExp('(?:^|\\n)\\s*($names):\\s*', caseSensitive: false);
  final matches = pattern.allMatches(text).toList();
  final result = <String, String>{};
  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    var value = text
        .substring(
          match.end,
          i + 1 < matches.length ? matches[i + 1].start : text.length,
        )
        .trim();
    value = value
        .replaceFirst(
          RegExp(r'\n\s*Data\s*:[\s\S]*$', caseSensitive: false),
          '',
        )
        .trim();
    if (value.startsWith('[') && value.endsWith(']')) {
      value = value.substring(1, value.length - 1).trim();
    }
    if (value.isNotEmpty) {
      final label = labels.firstWhere(
        (label) => label.toLowerCase() == match[1]!.toLowerCase(),
      );
      result[label] = value;
    }
  }
  return result;
}
