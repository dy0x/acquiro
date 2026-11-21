import 'package:material_ui/material_ui.dart';
import '../data/search_text.dart';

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
  final haystack = foldSearchText(text);
  final needle = foldSearchText(query);
  var index = haystack.indexOf(needle);
  while (index >= 0) {
    result.add(
      TextRange(start: offset + index, end: offset + index + needle.length),
    );
    index = haystack.indexOf(needle, index + needle.length);
  }
  return result;
}

class SearchMatchText extends StatelessWidget {
  final String text;
  final String query;
  final Color highlightColor;
  final TextStyle style;
  final List<TextRange> speechRanges;
  final Color? speechColor;
  const SearchMatchText({
    super.key,
    required this.text,
    required this.query,
    required this.highlightColor,
    required this.style,
    this.speechRanges = const [],
    this.speechColor,
  });
  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    final matches = searchMatchRanges(text, query);
    final boundaries = <int>{
      0,
      text.length,
      for (final r in matches) ...[r.start, r.end],
      for (final r in speechRanges) ...[r.start, r.end],
    }.toList()..sort();
    for (var i = 0; i < boundaries.length - 1; i++) {
      final start = boundaries[i];
      final end = boundaries[i + 1];
      spans.add(
        TextSpan(
          text: text.substring(start, end),
          style: TextStyle(
            color: speechRanges.any((r) => r.start <= start && start < r.end)
                ? speechColor
                : null,
            backgroundColor:
                matches.any((r) => r.start <= start && start < r.end)
                ? highlightColor
                : null,
          ),
        ),
      );
    }
    return Text.rich(TextSpan(children: spans), style: style);
  }
}
