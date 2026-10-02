import 'package:flutter/material.dart';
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
import '../theme/app_theme.dart';
import 'definition_overlay.dart';
import 'definition_panel.dart';

class TappableChineseText extends ConsumerStatefulWidget {
  final List<Segment> segments;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;
  final VoidCallback onTap;
  final String? verseContext;
  final String bookAbbr;
  final int chapter;
  final int verse;
  final TargetLanguage language;

  const TappableChineseText({
    super.key,
    required this.segments,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
    required this.onTap,
    this.verseContext,
    required this.bookAbbr,
    required this.chapter,
    required this.verse,
    required this.language,
  });

  @override
  ConsumerState<TappableChineseText> createState() =>
      _TappableChineseTextState();
}

class _TappableChineseTextState extends ConsumerState<TappableChineseText> {
  final _textKey = GlobalKey();

  List<(int, int, DictionaryEntry?)> _charRanges = [];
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
    _merged = _mergePunctuation(widget.segments);
    _charRanges = [];
    int cursor = 0;
    for (final (text, entry, _) in _merged) {
      _charRanges.add((cursor, cursor + text.length, entry));
      cursor += text.length;
    }
  }

  /// Returns both the entry and the _merged index at [globalOffset].
  (DictionaryEntry?, int?) _hitAtGlobal(Offset globalOffset) {
    final ctx = _textKey.currentContext;
    if (ctx == null) return (null, null);
    final para = ctx.findRenderObject();
    if (para is! RenderParagraph) return (null, null);

    final charIdx = para
        .getPositionForOffset(para.globalToLocal(globalOffset))
        .offset;
    for (int i = 0; i < _charRanges.length; i++) {
      final (start, end, entry) = _charRanges[i];
      if (charIdx >= start && charIdx < end) return (entry, i);
    }
    return (null, null);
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

  DefinitionSelectionContext? _buildSelectionContext(Offset globalPosition) {
    final (entry, idx) = _hitAtGlobal(globalPosition);
    if (entry == null || idx == null) return null;

    final selections = <ReaderSelection>[];
    int? selectedIndex;
    for (int i = 0; i < _merged.length; i++) {
      final itemEntry = _merged[i].$2;
      if (itemEntry == null) continue;
      if (i == idx) selectedIndex = selections.length;
      selections.add(_buildSelection(itemEntry, globalPosition));
    }

    if (selectedIndex == null || selections.isEmpty) return null;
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
  ) {
    return ReaderSelection(
      entry: entry,
      selectedText: entry.term,
      verseContext: widget.verseContext,
      bookAbbr: widget.bookAbbr,
      chapter: widget.chapter,
      verse: widget.verse,
      language: widget.language,
      anchorPosition: globalPosition,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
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

    for (int i = 0; i < _merged.length; i++) {
      final (text, entry, _) = _merged[i];
      final isActive = _activeIdx == i;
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
        TextSpan(
          children: [
            toneColoring
                ? chineseToneSpan(text: text, entry: entry, colors: colors)
                : TextSpan(text: text),
          ],
          style: isActive ? TextStyle(backgroundColor: colors.highlight) : null,
        ),
      );
    }

    return GestureDetector(
      onTapUp: _onTapUp,
      onLongPressStart: _onLongPressStart,
      onLongPressMoveUpdate: _onLongPressMoveUpdate,
      onLongPressEnd: _onLongPressEnd,
      behavior: HitTestBehavior.opaque,
      child: ChinesePinyinText(
        text: TextSpan(children: spans),
        style: textStyle,
        annotations: annotations,
        child: Text.rich(
          TextSpan(children: spans),
          key: _textKey,
          style: textStyle,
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
