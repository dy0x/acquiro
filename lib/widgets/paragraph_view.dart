import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/definition_panel_controller.dart';
import '../models/dictionary_entry.dart';
import '../data/preferences.dart';
import 'chinese_tone_spans.dart';
import 'chinese_pinyin_text.dart';
import '../models/language.dart';
import '../models/reader_selection.dart';
import '../models/verse.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'definition_overlay.dart';
import 'definition_panel.dart';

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
            (boxes.first.top + 24).clamp(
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
  List<String?> _charVerseTexts = [];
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

    final charIdx = para
        .getPositionForOffset(para.globalToLocal(globalOffset))
        .offset;
    for (int i = 0; i < _charRanges.length; i++) {
      final (start, end, entry) = _charRanges[i];
      if (charIdx >= start && charIdx < end) return (entry, i);
    }
    return (null, null);
  }

  String? _verseContextAt(int? idx) {
    if (idx == null || idx < 0 || idx >= _charVerseTexts.length) return null;
    return _charVerseTexts[idx];
  }

  Verse? _verseAt(int? idx) {
    if (idx == null || idx < 0 || idx >= _charVerses.length) return null;
    return _charVerses[idx];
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
      if (itemVerse.bookAbbr != verse.bookAbbr ||
          itemVerse.chapter != verse.chapter ||
          itemVerse.verse != verse.verse) {
        continue;
      }
      if (i == idx) selectedIndex = selections.length;
      selections.add(
        ReaderSelection(
          entry: itemEntry,
          selectedText: itemEntry.term,
          verseContext: _verseContextAt(i),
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
    _charVerseTexts = [];
    _charVerses = [];
    int cursor = 0;
    for (final (text, entry, _, verseText, verse) in merged) {
      _charRanges.add((cursor, cursor + text.length, entry));
      _charVerseTexts.add(verseText);
      _charVerses.add(verse);
      cursor += text.length;
    }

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
      final isActive = _activeIdx == i && !isVerseNum;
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
      spans.add(
        TextSpan(
          children: [
            !isVerseNum && toneColoring
                ? chineseToneSpan(text: text, entry: item.$2, colors: colors)
                : TextSpan(text: text),
          ],
          style: isVerseNum
              ? TextStyle(
                  fontSize: widget.fontSize * 0.55,
                  fontWeight: FontWeight.w600,
                  color: colors.verseNumber,
                )
              : isActive
              ? TextStyle(backgroundColor: colors.highlight)
              : null,
        ),
      );
    }

    return GestureDetector(
      onTapUp: _onTapUp,
      onLongPressStart: _onLongPressStart,
      onLongPressMoveUpdate: _onLongPressMoveUpdate,
      onLongPressEnd: _onLongPressEnd,
      behavior: HitTestBehavior.opaque,
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 48),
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
