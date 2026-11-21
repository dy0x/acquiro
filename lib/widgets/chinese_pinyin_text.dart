import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/dictionary_entry.dart';
import '../services/chinese_tones.dart';
import '../theme/app_theme.dart';

class PinyinAnnotation {
  final TextRange range;
  final String reading;
  final Color color;

  const PinyinAnnotation({
    required this.range,
    required this.reading,
    required this.color,
  });
}

List<PinyinAnnotation> pinyinAnnotations({
  required String text,
  required DictionaryEntry? entry,
  required int offset,
  required AppColors colors,
  required bool toneColoring,
}) {
  if (entry == null) return const [];
  final han = RegExp(r'^\p{Script=Han}$', unicode: true);
  final characters = text.runes.map(String.fromCharCode).toList();
  final count = characters.where(han.hasMatch).length;
  final syllables = ChineseTones.syllablesForReading(entry.reading, count);
  if (syllables == null) return const [];
  final tones = toneColoring
      ? ChineseTones.forReading(entry.reading, count)
      : null;
  final result = <PinyinAnnotation>[];
  var cursor = offset;
  var index = 0;
  for (final character in characters) {
    if (han.hasMatch(character)) {
      result.add(
        PinyinAnnotation(
          range: TextRange(start: cursor, end: cursor + character.length),
          reading: syllables[index],
          color: tones == null ? colors.muted : colors.toneColor(tones[index]),
        ),
      );
      index++;
    }
    cursor += character.length;
  }
  return result;
}

class ChinesePinyinText extends StatelessWidget {
  final InlineSpan text;
  final TextStyle style;
  final List<PinyinAnnotation> annotations;
  final Widget child;
  final List<TextRange> highlightRanges;
  final int searchRangeCount;
  final Color? searchColor;
  final Color? highlightColor;

  const ChinesePinyinText({
    super.key,
    required this.text,
    required this.style,
    required this.annotations,
    required this.child,
    this.highlightRanges = const [],
    this.searchRangeCount = 0,
    this.searchColor,
    this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {
    if (annotations.isEmpty) return child;
    return CustomPaint(
      foregroundPainter: _PinyinPainter(
        text: text,
        style: style,
        annotations: annotations,
        highlightRanges: highlightRanges,
        searchRangeCount: searchRangeCount,
        searchColor: searchColor,
        highlightColor: highlightColor,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      ),
      child: child,
    );
  }
}

class _PinyinPainter extends CustomPainter {
  final InlineSpan text;
  final TextStyle style;
  final List<PinyinAnnotation> annotations;
  final List<TextRange> highlightRanges;
  final int searchRangeCount;
  final Color? searchColor;
  final Color? highlightColor;
  final TextDirection textDirection;
  final TextScaler textScaler;

  const _PinyinPainter({
    required this.text,
    required this.style,
    required this.annotations,
    required this.highlightRanges,
    this.searchRangeCount = 0,
    this.searchColor,
    required this.highlightColor,
    required this.textDirection,
    required this.textScaler,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final paragraph = TextPainter(
      text: TextSpan(style: style, children: [text]),
      textAlign: TextAlign.start,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: size.width);
    final lines = paragraph.computeLineMetrics();
    final naturalMetrics = TextPainter(
      text: TextSpan(
        text: '国',
        style: TextStyle(
          fontFamily: style.fontFamily,
          fontSize: style.fontSize,
          fontWeight: style.fontWeight,
          fontStyle: style.fontStyle,
        ),
      ),
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout();
    final glyphAscent = naturalMetrics.computeLineMetrics().first.ascent;
    naturalMetrics.dispose();
    for (final annotation in annotations) {
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(
          baseOffset: annotation.range.start,
          extentOffset: annotation.range.end,
        ),
      );
      if (boxes.isEmpty) continue;
      final box = boxes.first;
      final line = lines.reduce(
        (a, b) =>
            (a.baseline - box.bottom).abs() < (b.baseline - box.bottom).abs()
            ? a
            : b,
      );
      final label = TextPainter(
        text: TextSpan(
          text: annotation.reading,
          style: TextStyle(
            fontFamily: style.fontFamily,
            fontSize: (style.fontSize ?? 20) * 0.45,
            height: 1,
            color: annotation.color,
            backgroundColor:
                highlightRanges.any(
                  (range) =>
                      range.start < annotation.range.end &&
                      range.end > annotation.range.start,
                )
                ? (highlightRanges
                          .take(searchRangeCount)
                          .any(
                            (range) =>
                                range.start < annotation.range.end &&
                                range.end > annotation.range.start,
                          )
                      ? searchColor
                      : highlightColor)
                : null,
          ),
        ),
        textDirection: textDirection,
        textScaler: textScaler,
      )..layout();
      final scale = math.min(1.0, (box.right - box.left) / label.width);
      final top = math.max(
        textScaler.scale((style.fontSize ?? 20) * 0.15),
        line.baseline - glyphAscent - label.height - 2,
      );
      canvas.save();
      canvas.translate((box.left + box.right - label.width * scale) / 2, top);
      canvas.scale(scale, 1);
      label.paint(canvas, Offset.zero);
      canvas.restore();
      label.dispose();
    }
    paragraph.dispose();
  }

  @override
  bool shouldRepaint(covariant _PinyinPainter oldDelegate) =>
      highlightRanges != oldDelegate.highlightRanges ||
      highlightColor != oldDelegate.highlightColor ||
      searchColor != oldDelegate.searchColor ||
      searchRangeCount != oldDelegate.searchRangeCount ||
      text != oldDelegate.text ||
      style != oldDelegate.style ||
      annotations != oldDelegate.annotations ||
      textDirection != oldDelegate.textDirection ||
      textScaler != oldDelegate.textScaler;
}
