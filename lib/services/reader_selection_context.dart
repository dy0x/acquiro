import '../data/definition_panel_controller.dart';
import '../models/dictionary_entry.dart';
import '../models/reader_selection.dart';
import '../models/verse.dart';
import 'segmentation_service.dart';

List<(String, DictionaryEntry?, int)> mergeLookupSegments(
  List<Segment> segments,
) {
  final result = <(String, DictionaryEntry?, int)>[];
  for (var i = 0; i < segments.length; i++) {
    final segment = segments[i];
    if (segment.isPunctuation && result.isNotEmpty) {
      final (text, entry, index) = result.removeLast();
      result.add((text + segment.text, entry, index));
    } else {
      result.add((segment.text, segment.entry, i));
    }
  }
  return result;
}

DefinitionSelectionContext buildChapterSelectionContext({
  required List<Verse> verses,
  required List<Segment> Function(Verse) getSegments,
  required ReaderSelection selected,
}) {
  final selections = <ReaderSelection>[];
  int? selectedIndex;
  final wordPattern = RegExp(
    r'[\p{L}\p{N}].*[\p{L}\p{N}]|[\p{L}\p{N}]',
    unicode: true,
  );
  for (final verse in verses) {
    final tokens = mergeLookupSegments(getSegments(verse));
    var offset = 0;
    for (var i = 0; i < tokens.length; i++) {
      final (text, entry, _) = tokens[i];
      final start = offset;
      offset += text.length;
      if (entry == null) continue;
      final match = wordPattern.firstMatch(text);
      if (verse.bookAbbr == selected.bookAbbr &&
          verse.chapter == selected.chapter &&
          verse.verse == selected.verse &&
          i == selected.tokenIndex) {
        selectedIndex = selections.length;
      }
      selections.add(
        ReaderSelection(
          entry: entry,
          selectedText: match?.group(0) ?? entry.term,
          tokenIndex: i,
          verseContext: verse.text,
          verseContextSelectionStart: start + (match?.start ?? 0),
          verseContextSelectionEnd: start + (match?.end ?? 0),
          bookAbbr: verse.bookAbbr,
          chapter: verse.chapter,
          verse: verse.verse,
          language: selected.language,
          anchorPosition: selected.anchorPosition,
        ),
      );
    }
  }
  if (selectedIndex == null) {
    return DefinitionSelectionContext(selections: [selected], selectedIndex: 0);
  }
  return DefinitionSelectionContext(
    selections: selections,
    selectedIndex: selectedIndex,
  );
}
