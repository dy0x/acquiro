import 'search_match_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dictionary_entry.dart';
import '../data/preferences.dart';
import 'chinese_tone_spans.dart';
import 'chinese_pinyin_text.dart';
import '../models/language.dart';
import '../models/reader_selection.dart';
import '../data/definition_panel_controller.dart';
import '../services/segmentation_service.dart';
import '../services/reader_selection_context.dart';
import '../theme/app_theme.dart';
import 'definition_overlay.dart';
import 'definition_panel.dart';
import 'rich_highlight_text.dart';
import 'text_hit_test.dart';

class TappableChineseText extends ConsumerStatefulWidget {
  final bool? showPinyin;
  final bool? toneColoring;
  final List<Segment> segments;
  final DefinitionSelectionContext Function(ReaderSelection)?
  selectionContextBuilder;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;
  final VoidCallback onTap;
  final String? verseContext;
  final String? sourceId;
  final String? sourceLabel;
  final String bookAbbr;
  final int chapter;
  final int verse;
  final TargetLanguage language;

  const TappableChineseText({
    super.key,
    required this.segments,
    this.selectionContextBuilder,
    this.showPinyin,
    this.toneColoring,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
    required this.onTap,
    this.verseContext,
    this.sourceId,
    this.sourceLabel,
    this.bookAbbr = '',
    this.chapter = 0,
    this.verse = 0,
    required this.language,
  });

  @override
  ConsumerState<TappableChineseText> createState() =>
      _TappableChineseTextState();
}

class _TappableChineseTextState extends ConsumerState<TappableChineseText> {
  final _textKey = GlobalKey();

  List<(int, int, DictionaryEntry?)> _charRanges = [];
  List<TextTokenRange> _hitRanges = [];
  List<(String, DictionaryEntry?, int)> _merged = [];

  // Index into _merged for the currently long-pressed segment
  int? _activeIdx;

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  @override
  void didUpdateWidget(TappableChineseText old) {
    super.didUpdateWidget(old);
    if (old.segments != widget.segments) _rebuild();
  }

  void _rebuild() {
    _merged = mergeLookupSegments(widget.segments);
    _charRanges = [];
    _hitRanges = [];
    int cursor = 0;
    for (final (text, entry, _) in _merged) {
      _charRanges.add((cursor, cursor + text.length, entry));
      _hitRanges.add(_wordRangeFor(text, cursor));
      cursor += text.length;
    }
  }

  /// Returns both the entry and the _merged index at [globalOffset].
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

  void _onLongPressStart(LongPressStartDetails details) {
    final (_, idx) = _hitAtGlobal(details.globalPosition);
    setState(() => _activeIdx = idx);
    final selectionContext = _buildSelectionContext(details.globalPosition);
    if (selectionContext != null) {
      _setSelectionContext(selectionContext);
      HapticFeedback.mediumImpact();
      _presentOverlay();
    }
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    final (_, idx) = _hitAtGlobal(details.globalPosition);
    if (idx != _activeIdx) setState(() => _activeIdx = idx);
    final selectionContext = _buildSelectionContext(details.globalPosition);
    if (selectionContext != null) {
      _setSelectionContext(selectionContext);
      _presentOverlay();
    }
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    WordDefinitionOverlay.hide();
    setState(() => _activeIdx = null);
  }

  void _onLongPressCancel() {
    WordDefinitionOverlay.hide();
    setState(() => _activeIdx = null);
  }

  Future<void> _onTapUp(TapUpDetails details) async {
    final selectionContext = _buildSelectionContext(details.globalPosition);
    if (selectionContext == null) {
      widget.onTap();
      return;
    }
    _setSelectionContext(selectionContext);
    WordDefinitionOverlay.hide();
    await showDefinitionPanel(context);
  }

  void _setSelectionContext(DefinitionSelectionContext selectionContext) {
    ProviderScope.containerOf(context, listen: false)
        .read(definitionPanelControllerProvider.notifier)
        .setSelectionContext(selectionContext);
  }

  DefinitionSelectionContext? _buildSelectionContext(
    Offset globalPosition, {
    int? tokenIndex,
  }) {
    final (entry, idx) = tokenIndex == null
        ? _hitAtGlobal(globalPosition)
        : (_merged[tokenIndex].$2, tokenIndex);
    if (entry == null || idx == null) return null;

    final selections = <ReaderSelection>[];
    int? selectedIndex;
    for (int i = 0; i < _merged.length; i++) {
      final itemEntry = _merged[i].$2;
      if (itemEntry == null) continue;
      if (i == idx) selectedIndex = selections.length;
      selections.add(_buildSelection(itemEntry, globalPosition, i));
    }

    if (selectedIndex == null || selections.isEmpty) return null;
    if (widget.selectionContextBuilder != null) {
      return widget.selectionContextBuilder!(selections[selectedIndex]);
    }
    return DefinitionSelectionContext(
      selections: selections,
      selectedIndex: selectedIndex,
    );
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

  ReaderSelection _buildSelection(
    DictionaryEntry entry,
    Offset globalPosition,
    int tokenIndex,
  ) {
    final selectedText = _displayTextForToken(_merged[tokenIndex].$1, entry);
    final selectionRange = _hitRanges[tokenIndex];
    return ReaderSelection(
      entry: entry,
      selectedText: selectedText,
      tokenIndex: tokenIndex,
      verseContext: widget.verseContext,
      verseContextSelectionStart: selectionRange.start,
      verseContextSelectionEnd: selectionRange.end,
      sourceId: widget.sourceId,
      sourceLabel: widget.sourceLabel,
      bookAbbr: widget.bookAbbr,
      chapter: widget.chapter,
      verse: widget.verse,
      language: widget.language,
      anchorPosition: globalPosition,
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

  int? _panelActiveIdx() {
    final state = ref.watch(definitionPanelControllerProvider);
    if (!state.isPanelOpen) return null;
    final selection = state.selection;
    if (selection == null ||
        selection.sourceId != widget.sourceId ||
        (selection.isTranscript &&
            selection.verseContext != widget.verseContext) ||
        selection.bookAbbr != widget.bookAbbr ||
        selection.chapter != widget.chapter ||
        selection.verse != widget.verse) {
      return null;
    }
    return selection.tokenIndex >= 0 && selection.tokenIndex < _merged.length
        ? selection.tokenIndex
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final panelActiveIdx = _panelActiveIdx();
    final toneColoring =
        (widget.toneColoring ?? ref.watch(toneColoringProvider)) &&
        widget.language == TargetLanguage.chineseCUV;
    final showPinyin =
        (widget.showPinyin ?? ref.watch(showPinyinProvider)) &&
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

    for (int i = 0; i < _merged.length; i++) {
      final (text, entry, _) = _merged[i];
      if (showPinyin) {
        annotations.addAll(
          pinyinAnnotations(
            text: text,
            entry: entry,
            offset: _charRanges[i].$1,
            colors: colors,
            toneColoring: toneColoring,
          ),
        );
      }
      spans.add(
        toneColoring
            ? chineseToneSpan(text: text, entry: entry, colors: colors)
            : TextSpan(text: text),
      );
    }

    final activeIdx = _activeIdx ?? panelActiveIdx;
    final search = SearchMatchScope.of(context);
    final highlightRanges =
        search != null &&
            search.chapter == widget.chapter &&
            search.verse == widget.verse
        ? searchMatchRanges(
            widget.segments.map((s) => s.text).join(),
            search.query,
          )
        : <TextRange>[];
    final searchRangeCount = highlightRanges.length;
    if (activeIdx != null && activeIdx >= 0 && activeIdx < _charRanges.length) {
      final (start, end, _) = _charRanges[activeIdx];
      highlightRanges.add(TextRange(start: start, end: end));
    }

    return Semantics(
      customSemanticsActions: {
        for (var i = 0; i < _merged.length; i++)
          if (_merged[i].$2 != null)
            CustomSemanticsAction(
              label:
                  'Look up ${_displayTextForToken(_merged[i].$1, _merged[i].$2!)}',
            ): () {
              final selectionContext = _buildSelectionContext(
                Offset.zero,
                tokenIndex: i,
              );
              if (selectionContext == null) return;
              _setSelectionContext(selectionContext);
              WordDefinitionOverlay.hide();
              showDefinitionPanel(context);
            },
      },
      child: GestureDetector(
        excludeFromSemantics: true,
        onTapUp: _onTapUp,
        onLongPressStart: _onLongPressStart,
        onLongPressMoveUpdate: _onLongPressMoveUpdate,
        onLongPressEnd: _onLongPressEnd,
        onLongPressCancel: _onLongPressCancel,
        behavior: HitTestBehavior.opaque,
        child: ChinesePinyinText(
          text: TextSpan(children: spans),
          style: textStyle,
          annotations: annotations,
          highlightRanges: highlightRanges,
          searchRangeCount: searchRangeCount,
          searchColor: colors.searchHighlight,
          highlightColor: colors.accentWash,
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
}
