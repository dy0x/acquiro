import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/dictionary_entry.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'definition_sheet.dart';

/// Renders segmented Chinese text using pure TextSpan (no WidgetSpan) so that
/// Flutter's text layout engine handles baseline alignment and line-breaking
/// (including Chinese no-break-before-punctuation rules) correctly.
///
///   - Tap anywhere  → calls [onTap] (verse toggles its translation)
///   - Long press a known word → shows dictionary popup
class TappableChineseText extends StatefulWidget {
  final List<Segment> segments;
  final AppColors colors;
  final VoidCallback onTap;

  const TappableChineseText({
    super.key,
    required this.segments,
    required this.colors,
    required this.onTap,
  });

  @override
  State<TappableChineseText> createState() => _TappableChineseTextState();
}

class _TappableChineseTextState extends State<TappableChineseText> {
  final List<LongPressGestureRecognizer> _recognizers = [];

  @override
  void initState() {
    super.initState();
    _buildRecognizers();
  }

  @override
  void didUpdateWidget(TappableChineseText old) {
    super.didUpdateWidget(old);
    if (old.segments != widget.segments) {
      _disposeRecognizers();
      _buildRecognizers();
    }
  }

  void _buildRecognizers() {
    for (final seg in widget.segments) {
      final entry = seg.entry;
      if (entry != null && !seg.isPunctuation) {
        _recognizers.add(LongPressGestureRecognizer()
          ..onLongPress = () => _onLongPress(entry));
      } else {
        _recognizers.add(LongPressGestureRecognizer()); // no-op placeholder
      }
    }
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  void _onLongPress(DictionaryEntry entry) {
    HapticFeedback.mediumImpact();
    showDefinitionSheet(context, entry, widget.colors);
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    // Merge punctuation onto the preceding word span so the line-breaker
    // never places punctuation at the start of a new line.
    final merged = _mergePunctuation(widget.segments);

    final spans = <InlineSpan>[];
    for (final (text, entry, recIdx) in merged) {
      spans.add(TextSpan(
        text: text,
        recognizer: entry != null ? _recognizers[recIdx] : null,
        style: TextStyle(color: colors.text),
      ));
    }

    // GestureDetector wraps the whole block for tap → verse translation.
    // LongPressGestureRecognizer on individual spans handles word lookup.
    // These two gesture types don't conflict in Flutter's gesture arena.
    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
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

  /// Returns (displayText, dictionaryEntry | null, originalSegmentIndex).
  /// Punctuation segments are appended to the text of the preceding entry
  /// instead of becoming their own spans.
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
