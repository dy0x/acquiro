import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../models/dictionary_entry.dart';
import '../models/verse.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'definition_overlay.dart';

class ParagraphView extends StatefulWidget {
  final List<Verse> targetVerses;
  final List<Segment> Function(Verse) getSegments;
  final bool hasDictionary;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;

  const ParagraphView({
    super.key,
    required this.targetVerses,
    required this.getSegments,
    required this.hasDictionary,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
  });

  @override
  State<ParagraphView> createState() => _ParagraphViewState();
}

class _ParagraphViewState extends State<ParagraphView> {
  final _textKey = GlobalKey();

  List<(int, int, DictionaryEntry?)> _charRanges = [];
  int? _activeIdx;

  @override
  void didUpdateWidget(ParagraphView old) {
    super.didUpdateWidget(old);
    // Ranges are rebuilt in build(); no separate state needed
  }

  List<(String, DictionaryEntry?, int)> _buildMergedSpans() {
    final allMerged = <(String, DictionaryEntry?, int)>[];
    for (final verse in widget.targetVerses) {
      // verse number pseudo-span (no entry)
      allMerged.add(('${verse.verse} ', null, -1));

      if (widget.hasDictionary) {
        final segs = widget.getSegments(verse);
        allMerged.addAll(_mergePunctuation(segs));
      } else {
        allMerged.add((verse.text, null, -1));
      }

      allMerged.add((' ', null, -1)); // inter-verse space
    }
    return allMerged;
  }

  (DictionaryEntry?, int?) _hitAtGlobal(Offset globalOffset) {
    final ctx = _textKey.currentContext;
    if (ctx == null) return (null, null);
    final para = ctx.findRenderObject();
    if (para is! RenderParagraph) return (null, null);

    final charIdx =
        para.getPositionForOffset(para.globalToLocal(globalOffset)).offset;
    for (int i = 0; i < _charRanges.length; i++) {
      final (start, end, entry) = _charRanges[i];
      if (charIdx >= start && charIdx < end) return (entry, i);
    }
    return (null, null);
  }

  void _onLongPressStart(LongPressStartDetails d) {
    final (entry, idx) = _hitAtGlobal(d.globalPosition);
    setState(() => _activeIdx = idx);
    if (entry != null) {
      HapticFeedback.mediumImpact();
      WordDefinitionOverlay.show(
        context: context,
        entry: entry,
        globalPosition: d.globalPosition,
        colors: widget.colors,
        fontFamily: widget.fontFamily,
      );
    }
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails d) {
    final (entry, idx) = _hitAtGlobal(d.globalPosition);
    if (idx != _activeIdx) setState(() => _activeIdx = idx);
    WordDefinitionOverlay.update(
      entry: entry,
      globalPosition: d.globalPosition,
    );
  }

  void _onLongPressEnd(LongPressEndDetails d) {
    setState(() => _activeIdx = null);
    WordDefinitionOverlay.hide();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final merged = _buildMergedSpans();

    // Rebuild char ranges
    _charRanges = [];
    int cursor = 0;
    for (final (text, entry, _) in merged) {
      _charRanges.add((cursor, cursor + text.length, entry));
      cursor += text.length;
    }

    final spans = <InlineSpan>[];
    for (int i = 0; i < merged.length; i++) {
      final (text, _, segIdx) = merged[i];
      final isVerseNum = segIdx == -1 &&
          RegExp(r'^\d+ $').hasMatch(text);
      final isActive = _activeIdx == i && !isVerseNum;
      spans.add(TextSpan(
        text: text,
        style: isVerseNum
            ? TextStyle(
                fontSize: widget.fontSize * 0.55,
                fontWeight: FontWeight.w600,
                color: colors.verseNumber,
              )
            : isActive
                ? TextStyle(backgroundColor: colors.highlight)
                : null,
      ));
    }

    return GestureDetector(
      onLongPressStart: _onLongPressStart,
      onLongPressMoveUpdate: _onLongPressMoveUpdate,
      onLongPressEnd: _onLongPressEnd,
      behavior: HitTestBehavior.opaque,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 48),
        child: Text.rich(
          TextSpan(children: spans),
          key: _textKey,
          style: TextStyle(
            fontSize: widget.fontSize,
            height: 1.9,
            color: colors.text,
            letterSpacing: 0.2,
            fontFamily: widget.fontFamily,
          ),
        ),
      ),
    );
  }

  static List<(String, DictionaryEntry?, int)> _mergePunctuation(
      List<Segment> segs) {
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
