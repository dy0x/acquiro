import 'package:flutter/material.dart';

class SearchMatchScope extends InheritedWidget {
  final String query;
  final int verse;
  final int chapter;
  const SearchMatchScope({
    super.key,
    required this.query,
    required this.verse,
    required this.chapter,
    required super.child,
  });
  static SearchMatchScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SearchMatchScope>();
  @override
  bool updateShouldNotify(SearchMatchScope oldWidget) =>
      query != oldWidget.query ||
      verse != oldWidget.verse ||
      chapter != oldWidget.chapter;
}

List<TextRange> searchMatchRanges(String text, String query, {int offset = 0}) {
  if (query.isEmpty) return [];
  final result = <TextRange>[];
  final pattern = RegExp(RegExp.escape(query), caseSensitive: false);
  for (final match in pattern.allMatches(text)) {
    result.add(TextRange(start: offset + match.start, end: offset + match.end));
  }
  return result;
}

class SearchMatchText extends StatelessWidget {
  final String text;
  final String query;
  final Color highlightColor;
  final TextStyle style;
  const SearchMatchText({
    super.key,
    required this.text,
    required this.query,
    required this.highlightColor,
    required this.style,
  });
  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final range in searchMatchRanges(text, query)) {
      spans.add(TextSpan(text: text.substring(cursor, range.start)));
      spans.add(
        TextSpan(
          text: text.substring(range.start, range.end),
          style: TextStyle(backgroundColor: highlightColor),
        ),
      );
      cursor = range.end;
    }
    spans.add(TextSpan(text: text.substring(cursor)));
    return Text.rich(TextSpan(children: spans), style: style);
  }
}
