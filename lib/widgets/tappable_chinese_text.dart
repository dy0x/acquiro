import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/dictionary_entry.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'definition_sheet.dart';

/// Renders segmented Chinese text where:
///   - Tap anywhere → calls [onTap] (verse toggles its translation)
///   - Long press on a known word → shows dictionary popup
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
  int? _pressedIndex;

  void _onWordLongPress(int index, DictionaryEntry entry) {
    HapticFeedback.mediumImpact();
    setState(() => _pressedIndex = index);
    showDefinitionSheet(context, entry, widget.colors).then((_) {
      if (mounted) setState(() => _pressedIndex = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final spans = <InlineSpan>[];

    for (int i = 0; i < widget.segments.length; i++) {
      final seg = widget.segments[i];
      final isPressed = _pressedIndex == i;
      final hasDef = seg.entry != null && !seg.isPunctuation;
      final idx = i;
      final entry = seg.entry;

      if (hasDef) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.ideographic,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onLongPress: () => _onWordLongPress(idx, entry!),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: isPressed ? colors.highlight : Colors.transparent,
                borderRadius: BorderRadius.circular(3),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Text(
                seg.text,
                style: TextStyle(fontSize: 20, height: 1.9, color: colors.text),
              ),
            ),
          ),
        ));
      } else {
        // Punctuation or unknown — still tappable for verse toggle
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.ideographic,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Text(
              seg.text,
              style: TextStyle(
                fontSize: 20,
                height: 1.9,
                color: seg.isPunctuation ? colors.muted : colors.text,
              ),
            ),
          ),
        ));
      }
    }

    return Text.rich(TextSpan(children: spans));
  }
}
