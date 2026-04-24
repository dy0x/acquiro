import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../models/dictionary_entry.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'definition_overlay.dart';

class TappableChineseText extends StatefulWidget {
  final List<Segment> segments;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;
  final VoidCallback onTap;

  const TappableChineseText({
    super.key,
    required this.segments,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
    required this.onTap,
  });

  @override
  State<TappableChineseText> createState() => _TappableChineseTextState();
}

class _TappableChineseTextState extends State<TappableChineseText> {
  final _textKey = GlobalKey();

  // Character-range index built from merged spans: (start, end, entry)
  List<(int, int, DictionaryEntry?)> _charRanges = [];

  List<(String, DictionaryEntry?, int)> _merged = [];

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

  DictionaryEntry? _entryAtGlobal(Offset globalOffset) {
    final ctx = _textKey.currentContext;
    if (ctx == null) return null;
    final para = ctx.findRenderObject();
    if (para is! RenderParagraph) return null;

    final local = para.globalToLocal(globalOffset);
    final textPos = para.getPositionForOffset(local);
    final charIdx = textPos.offset;

    for (final (start, end, entry) in _charRanges) {
      if (charIdx >= start && charIdx < end) return entry;
    }
    return null;
  }

  void _onLongPressStart(LongPressStartDetails details) {
    final entry = _entryAtGlobal(details.globalPosition);
    if (entry != null) {
      WordDefinitionOverlay.show(
        context: context,
        entry: entry,
        globalPosition: details.globalPosition,
        colors: widget.colors,
        fontFamily: widget.fontFamily,
      );
    }
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    final entry = _entryAtGlobal(details.globalPosition);
    WordDefinitionOverlay.update(
      entry: entry,
      globalPosition: details.globalPosition,
    );
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    WordDefinitionOverlay.hide();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final spans = <InlineSpan>[];

    for (final (text, _, _) in _merged) {
      spans.add(TextSpan(text: text));
    }

    return GestureDetector(
      onTap: widget.onTap,
      onLongPressStart: _onLongPressStart,
      onLongPressMoveUpdate: _onLongPressMoveUpdate,
      onLongPressEnd: _onLongPressEnd,
      behavior: HitTestBehavior.opaque,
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
