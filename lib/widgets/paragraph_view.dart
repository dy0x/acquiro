import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/dictionary_entry.dart';
import '../models/verse.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'definition_sheet.dart';

/// Renders a full chapter as flowing paragraph text with inline verse numbers.
/// Uses pure TextSpan throughout so baseline alignment and Chinese line-breaking
/// (no orphaned punctuation) work correctly.
class ParagraphView extends StatefulWidget {
  final List<Verse> targetVerses;
  final List<Segment> Function(Verse) getSegments;
  final bool hasDictionary;
  final AppColors colors;

  const ParagraphView({
    super.key,
    required this.targetVerses,
    required this.getSegments,
    required this.hasDictionary,
    required this.colors,
  });

  @override
  State<ParagraphView> createState() => _ParagraphViewState();
}

class _ParagraphViewState extends State<ParagraphView> {
  // All long-press recognizers keyed by a unique id per word
  final Map<int, LongPressGestureRecognizer> _recognizers = {};
  int _nextId = 0;

  int _allocId(DictionaryEntry entry) {
    final id = _nextId++;
    _recognizers[id] = LongPressGestureRecognizer()
      ..onLongPress = () {
        HapticFeedback.mediumImpact();
        showDefinitionSheet(context, entry, widget.colors);
      };
    return id;
  }

  @override
  void dispose() {
    for (final r in _recognizers.values) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _recognizers.clear();
    _nextId = 0;

    final colors = widget.colors;
    final spans = <InlineSpan>[];

    for (int vi = 0; vi < widget.targetVerses.length; vi++) {
      final verse = widget.targetVerses[vi];

      // Inline verse number — small, superscript-style
      spans.add(TextSpan(
        text: '${verse.verse} ',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: colors.verseNumber,
          height: 1.9,
        ),
      ));

      if (widget.hasDictionary) {
        final segs = widget.getSegments(verse);
        final merged = _mergePunctuation(segs);
        for (final (text, entry, _) in merged) {
          final recId = entry != null ? _allocId(entry) : null;
          spans.add(TextSpan(
            text: text,
            recognizer: recId != null ? _recognizers[recId] : null,
            style: TextStyle(color: colors.text),
          ));
        }
      } else {
        spans.add(TextSpan(
          text: verse.text,
          style: TextStyle(color: colors.text),
        ));
      }

      if (vi < widget.targetVerses.length - 1) {
        spans.add(const TextSpan(text: ' '));
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 48),
      child: Text.rich(
        TextSpan(children: spans),
        style: TextStyle(
          fontSize: 20,
          height: 1.9,
          color: colors.text,
          letterSpacing: 0.2,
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
