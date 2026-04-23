import 'package:flutter/material.dart';

import '../models/verse.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'definition_sheet.dart';

/// Renders a full chapter as flowing paragraph text with inline verse numbers.
/// Long press on a known word → dictionary. No verse translation (reading mode).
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
  int? _pressedIdx; // global segment index for highlight

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _buildParagraphs(colors),
      ),
    );
  }

  List<Widget> _buildParagraphs(AppColors colors) {
    // Group verses into paragraphs roughly by chapter sections (every ~5 verses)
    // For now render as one paragraph — grouping can be added with pericope data later
    final spans = <InlineSpan>[];
    int globalIdx = 0;

    for (final verse in widget.targetVerses) {
      // Verse number superscript
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: Padding(
          padding: const EdgeInsets.only(right: 2),
          child: Text(
            '${verse.verse} ',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: colors.verseNumber,
              height: 1,
            ),
          ),
        ),
      ));

      if (widget.hasDictionary) {
        final segs = widget.getSegments(verse);
        for (int i = 0; i < segs.length; i++) {
          final seg = segs[i];
          final gIdx = globalIdx++;
          final hasDef = seg.entry != null && !seg.isPunctuation;

          spans.add(WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.ideographic,
            child: _WordSpan(
              text: seg.text,
              hasDef: hasDef,
              isPressed: _pressedIdx == gIdx,
              colors: colors,
              onLongPress: hasDef
                  ? () {
                      setState(() => _pressedIdx = gIdx);
                      showDefinitionSheet(context, seg.entry!, colors).then((_) {
                        if (mounted) setState(() => _pressedIdx = null);
                      });
                    }
                  : null,
            ),
          ));
        }
      } else {
        // Plain text verse
        spans.add(TextSpan(
          text: verse.text,
          style: TextStyle(fontSize: 20, height: 1.9, color: colors.text),
        ));
      }

      // Space between verses (not newline — they flow together)
      if (verse != widget.targetVerses.last) {
        spans.add(const TextSpan(text: ' '));
      }
    }

    return [
      Text.rich(
        TextSpan(children: spans),
        style: TextStyle(fontSize: 20, height: 1.9, color: colors.text),
      ),
    ];
  }
}

class _WordSpan extends StatelessWidget {
  final String text;
  final bool hasDef;
  final bool isPressed;
  final AppColors colors;
  final VoidCallback? onLongPress;

  const _WordSpan({
    required this.text,
    required this.hasDef,
    required this.isPressed,
    required this.colors,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: isPressed ? colors.highlight : Colors.transparent,
          borderRadius: BorderRadius.circular(3),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 20,
            height: 1.9,
            color: colors.text,
          ),
        ),
      ),
    );
  }
}
