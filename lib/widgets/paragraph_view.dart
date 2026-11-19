import 'search_match_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/definition_panel_controller.dart';
import '../data/preferences.dart';
import 'chinese_tone_spans.dart';
import 'chinese_pinyin_text.dart';
import '../models/dictionary_entry.dart';
import '../models/language.dart';
import '../models/reader_selection.dart';
import '../models/verse.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'definition_overlay.dart';
import 'definition_panel.dart';
import 'rich_highlight_text.dart';
import 'text_hit_test.dart';

class ParagraphView extends ConsumerStatefulWidget {
  final List<Verse> targetVerses;
  final List<Segment> Function(Verse) getSegments;
  final bool hasDictionary;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;
  final TargetLanguage language;
  final int? initialVerse;

  const ParagraphView({
    super.key,
    required this.targetVerses,
    required this.getSegments,
    required this.hasDictionary,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
    required this.language,
    this.initialVerse,
  });

  @override
  ConsumerState<ParagraphView> createState() => _ParagraphViewState();
}

class _ParagraphViewState extends ConsumerState<ParagraphView> {
  final _textKey = GlobalKey();
  final _scrollController = ScrollController();
  bool _positionPending = true;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _positionSelectedVerse() {
    final verse = widget.initialVerse;
    if (!mounted || verse == null || !_scrollController.hasClients) return;
    final paragraph = _textKey.currentContext?.findRenderObject();
    if (paragraph is! RenderParagraph) return;
    final text = paragraph.text.toPlainText();
    var offset = 0;
    for (final item in widget.targetVerses) {
      if (item.verse == verse) {
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(
            baseOffset: offset,
            extentOffset: offset + '${item.verse} '.length,
          ),
        );
        if (boxes.isNotEmpty) {
          _scrollController.jumpTo(
            boxes.first.top.clamp(
              0.0,
              _scrollController.position.maxScrollExtent,
            ),
          );
        }
        return;
      }
      offset += '${item.verse} '.length + item.text.length + 1;
      if (offset >= text.length) return;
    }
  }

  List<(int, int, DictionaryEntry?)> _charRanges = [];
  List<TextTokenRange> _hitRanges = [];
  List<String> _charTexts = [];
  List<String?> _charVerseTexts = [];
  List<TextRange?> _charVerseRanges = [];
  List<Verse?> _charVerses = [];
  int? _activeIdx;

  @override
  void didUpdateWidget(ParagraphView old) {
    super.didUpdateWidget(old);
    if (old.initialVerse != widget.initialVerse ||
        old.targetVerses != widget.targetVerses) {
      _positionPending = true;
    }
    // Ranges are rebuilt in build(); no separate state needed
  }

  List<(String, DictionaryEntry?, int, String?, Verse?)> _buildMergedSpans() {
    final allMerged = <(String, DictionaryEntry?, int, String?, Verse?)>[];
    for (final verse in widget.targetVerses) {
      final vText = verse.text;
      allMerged.add(('${verse.verse} ', null, -1, null, null));

      if (widget.hasDictionary) {
        final segs = widget.getSegments(verse);
        for (final (text, entry, idx) in _mergePunctuation(segs)) {
          allMerged.add((text, entry, idx, vText, verse));
        }
      } else {
        allMerged.add((vText, null, -1, vText, verse));
      }

      allMerged.add((' ', null, -1, null, null));
    }
    return allMerged;
  }

  (DictionaryEntry?, int?) _hitAtGlobal(Offset globalOffset) {
    final ctx = _textKey.currentContext;
    if (ctx == null) return (null, null);
    final para = ctx.findRenderObject();
    if (para is! RenderParagraph) return (null, null);

    final idx = hitTestTextToken(
      paragraph: para,
      globalOffset: globalOffset,
      ranges: _hitRanges,
    );
    if (idx == null) return (null, null);

    return (_charRanges[idx].$3, idx);
  }

  String? _verseContextAt(int? idx) {
    if (idx == null || idx < 0 || idx >= _charVerseTexts.length) return null;
    return _charVerseTexts[idx];
  }

  String? _tokenTextAt(int? idx) {
    if (idx == null || idx < 0 || idx >= _charTexts.length) return null;
    return _charTexts[idx];
  }

  Verse? _verseAt(int? idx) {
    if (idx == null || idx < 0 || idx >= _charVerses.length) return null;
    return _charVerses[idx];
  }

  TextRange? _verseRangeAt(int? idx) {
    if (idx == null || idx < 0 || idx >= _charVerseRanges.length) return null;
    return _charVerseRanges[idx];
  }

  void _onLongPressStart(LongPressStartDetails d) {
    final (_, idx) = _hitAtGlobal(d.globalPosition);
    setState(() => _activeIdx = idx);
    final selectionContext = _buildSelectionContext(d.globalPosition);
    if (selectionContext != null) {
      _setSelectionContext(selectionContext);
      HapticFeedback.mediumImpact();
      _presentOverlay();
    }
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails d) {
    final (_, idx) = _hitAtGlobal(d.globalPosition);
    if (idx != _activeIdx) setState(() => _activeIdx = idx);
    final selectionContext = _buildSelectionContext(d.globalPosition);
    if (selectionContext != null) {
      _setSelectionContext(selectionContext);
      _presentOverlay();
    }
  }

  void _onLongPressEnd(LongPressEndDetails d) {
    WordDefinitionOverlay.hide();
    setState(() => _activeIdx = null);
  }

  void _onLongPressCancel() {
    WordDefinitionOverlay.hide();
    setState(() => _activeIdx = null);
  }

  Future<void> _onTapUp(TapUpDetails details) async {
    final selectionContext = _buildSelectionContext(details.globalPosition);
    if (selectionContext == null) return;
    _setSelectionContext(selectionContext);
    WordDefinitionOverlay.hide();
    await showDefinitionPanel(context);
  }

  void _setSelectionContext(DefinitionSelectionContext selectionContext) {
    ProviderScope.containerOf(context, listen: false)
        .read(definitionPanelControllerProvider.notifier)
        .setSelectionContext(selectionContext);
  }

  DefinitionSelectionContext? _buildSelectionContext(Offset globalPosition) {
    final (entry, idx) = _hitAtGlobal(globalPosition);
    final verse = _verseAt(idx);
    if (entry == null || idx == null || verse == null) return null;

    final selections = <ReaderSelection>[];
    int? selectedIndex;
    for (int i = 0; i < _charRanges.length; i++) {
      final itemEntry = _charRanges[i].$3;
      final itemVerse = _verseAt(i);
      if (itemEntry == null || itemVerse == null) continue;
      if (i == idx) selectedIndex = selections.length;
      final selectedText = _displayTextForToken(
        _tokenTextAt(i) ?? '',
        itemEntry,
      );
      final selectionRange = _verseRangeAt(i);
      selections.add(
        ReaderSelection(
          entry: itemEntry,
          selectedText: selectedText,
          tokenIndex: i,
          verseContext: _verseContextAt(i),
          verseContextSelectionStart: selectionRange?.start,
          verseContextSelectionEnd: selectionRange?.end,
          bookAbbr: itemVerse.bookAbbr,
          chapter: itemVerse.chapter,
          verse: itemVerse.verse,
          language: widget.language,
          anchorPosition: globalPosition,
        ),
      );
    }

    if (selectedIndex == null || selections.isEmpty) return null;
    return DefinitionSelectionContext(
      selections: selections,
      selectedIndex: selectedIndex,
    );
  }

  String _displayTextForToken(String tokenText, DictionaryEntry entry) {
    final trimmed = tokenText.trim().replaceAll(
      RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true),
      '',
    );
    return trimmed.isNotEmpty ? trimmed : entry.term;
  }

  TextTokenRange _wordRangeFor(String text, int baseOffset) {
    final match = RegExp(
      r'[\p{L}\p{N}].*[\p{L}\p{N}]|[\p{L}\p{N}]',
      unicode: true,
    ).firstMatch(text);
    if (match == null) return (start: baseOffset, end: baseOffset);
    return (start: baseOffset + match.start, end: baseOffset + match.end);
  }

  void _presentOverlay() {
    final container = ProviderScope.containerOf(context, listen: false);
    final controller = container.read(
      definitionPanelControllerProvider.notifier,
    );
    final state = container.read(definitionPanelControllerProvider);
    final selection = state.selection;
    if (selection == null) return;

    WordDefinitionOverlay.show(
      context: context,
      selection: selection,
      colors: widget.colors,
      fontFamily: widget.fontFamily,
      canMovePrevious: state.canSelectPrevious,
      canMoveNext: state.canSelectNext,
      onMovePrevious: state.canSelectPrevious
          ? () {
              controller.selectPrevious();
              _presentOverlay();
            }
          : null,
      onMoveNext: state.canSelectNext
          ? () {
              controller.selectNext();
              _presentOverlay();
            }
          : null,
      onExpand: () async {
        WordDefinitionOverlay.hide();
        await showDefinitionPanel(context);
      },
    );
  }

  int? _panelActiveIdx() {
    final state = ref.watch(definitionPanelControllerProvider);
    if (!state.isPanelOpen) return null;
    final selection = state.selection;
    if (selection == null) return null;

    final index = selection.tokenIndex;
    if (index < 0 || index >= _charRanges.length) return null;
    final verse = _verseAt(index);
    if (verse == null ||
        verse.bookAbbr != selection.bookAbbr ||
        verse.chapter != selection.chapter ||
        verse.verse != selection.verse) {
      return null;
    }
    return index;
  }

  @override
  Widget build(BuildContext context) {
    if (_positionPending) {
      _positionPending = false;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _positionSelectedVerse(),
      );
    }
    final colors = widget.colors;
    final merged = _buildMergedSpans();

    // Rebuild char ranges
    _charRanges = [];
    _hitRanges = [];
    _charTexts = [];
    _charVerseTexts = [];
    _charVerseRanges = [];
    _charVerses = [];
    int cursor = 0;
    final verseOffsets = <String, int>{};
    for (final (text, entry, _, verseText, verse) in merged) {
      _charRanges.add((cursor, cursor + text.length, entry));
      _hitRanges.add(_wordRangeFor(text, cursor));
      _charTexts.add(text);
      _charVerseTexts.add(verseText);
      if (verse == null) {
        _charVerseRanges.add(null);
      } else {
        final key = '${verse.bookAbbr}.${verse.chapter}.${verse.verse}';
        final verseOffset = verseOffsets[key] ?? 0;
        final wordRange = _wordRangeFor(text, verseOffset);
        _charVerseRanges.add(
          TextRange(start: wordRange.start, end: wordRange.end),
        );
        verseOffsets[key] = verseOffset + text.length;
      }
      _charVerses.add(verse);
      cursor += text.length;
    }

    final panelActiveIdx = _panelActiveIdx();
    final toneColoring =
        ref.watch(toneColoringProvider) &&
        widget.language == TargetLanguage.chineseCUV;
    final showPinyin =
        ref.watch(showPinyinProvider) &&
        widget.language == TargetLanguage.chineseCUV;
    final annotations = <PinyinAnnotation>[];
    final textStyle = TextStyle(
      fontSize: widget.fontSize,
      height: showPinyin ? 2.8 : 1.9,
      color: colors.text,
      letterSpacing: 0.2,
      fontFamily: widget.fontFamily,
    );
    final spans = <InlineSpan>[];
    for (int i = 0; i < merged.length; i++) {
      final item = merged[i];
      final text = item.$1;
      final segIdx = item.$3;
      final isVerseNum = segIdx == -1 && RegExp(r'^\d+ $').hasMatch(text);
      if (showPinyin && !isVerseNum) {
        annotations.addAll(
          pinyinAnnotations(
            text: text,
            entry: item.$2,
            offset: _charRanges[i].$1,
            colors: colors,
            toneColoring: toneColoring,
          ),
        );
      }
      if (!isVerseNum && toneColoring) {
        spans.add(chineseToneSpan(text: text, entry: item.$2, colors: colors));
        continue;
      }
      spans.add(
        TextSpan(
          text: text,
          style: isVerseNum
              ? TextStyle(
                  fontSize: widget.fontSize * 0.55,
                  fontWeight: FontWeight.w600,
                  color: colors.verseNumber,
                )
              : null,
        ),
      );
    }

    final activeIdx = _activeIdx ?? panelActiveIdx;
    final highlightRanges = <TextRange>[];
    final search = SearchMatchScope.of(context);
    var searchOffset = 0;
    for (final verse in widget.targetVerses) {
      searchOffset += '${verse.verse} '.length;
      if (search != null &&
          verse.chapter == search.chapter &&
          verse.verse == search.verse) {
        highlightRanges.addAll(
          searchMatchRanges(verse.text, search.query, offset: searchOffset),
        );
      }
      searchOffset += verse.text.length + 1;
    }
    final searchRangeCount = highlightRanges.length;
    if (activeIdx != null && activeIdx >= 0 && activeIdx < _charRanges.length) {
      final (start, end, entry) = _charRanges[activeIdx];
      if (entry != null) {
        highlightRanges.add(TextRange(start: start, end: end));
      }
    }

    return GestureDetector(
      onTapUp: _onTapUp,
      onLongPressStart: _onLongPressStart,
      onLongPressMoveUpdate: _onLongPressMoveUpdate,
      onLongPressEnd: _onLongPressEnd,
      onLongPressCancel: _onLongPressCancel,
      behavior: HitTestBehavior.opaque,
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.paddingOf(context).bottom + 96,
        ),
        child: ChinesePinyinText(
          text: TextSpan(children: spans),
          style: textStyle,
          annotations: annotations,
          highlightRanges: highlightRanges,
          highlightColor: colors.accentWash,
          searchRangeCount: searchRangeCount,
          searchColor: colors.searchHighlight,
          child: RichHighlightText(
            text: TextSpan(children: spans),
            textKey: _textKey,
            textAlign: TextAlign.start,
            textScaler: MediaQuery.textScalerOf(context),
            highlightColor: colors.accentWash,
            highlightRanges: highlightRanges,
            searchRangeCount: searchRangeCount,
            searchColor: colors.searchHighlight,
            style: textStyle,
          ),
        ),
      ),
    );
  }

  static List<(String, DictionaryEntry?, int)> _mergePunctuation(
    List<Segment> segs,
  ) {
    final result = <(String, DictionaryEntry?, int)>[];
    for (int i = 0; i < segs.length; i++) {
      final seg = segs[i];
      if (seg.isPunctuation && result.isNotEmpty) {
        final (prevText, prevEntry, prevIdx) = result.removeLast();
        result.add((prevText + seg.text, prevEntry, prevIdx));
      } else {
        result.add((seg.text, seg.entry, i));
      }
    }
    return result;
  }
}
