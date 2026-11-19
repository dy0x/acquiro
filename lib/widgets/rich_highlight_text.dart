import 'package:material_ui/material_ui.dart';

class RichHighlightText extends StatelessWidget {
  final InlineSpan text;
  final TextStyle style;
  final TextAlign textAlign;
  final TextScaler textScaler;
  final Color highlightColor;
  final List<TextRange> highlightRanges;
  final int searchRangeCount;
  final Color? searchColor;
  final Key? textKey;

  const RichHighlightText({
    super.key,
    required this.text,
    required this.style,
    required this.textAlign,
    required this.textScaler,
    required this.highlightColor,
    required this.highlightRanges,
    this.searchRangeCount = 0,
    this.searchColor,
    this.textKey,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RichHighlightPainter(
        text: text,
        style: style,
        textAlign: textAlign,
        textDirection: Directionality.of(context),
        textScaler: textScaler,
        highlightColor: highlightColor,
        highlightRanges: highlightRanges,
        searchRangeCount: searchRangeCount,
        searchColor: searchColor,
      ),
      child: Text.rich(
        text,
        key: textKey,
        textAlign: textAlign,
        textScaler: textScaler,
        style: style,
      ),
    );
  }
}

class _RichHighlightPainter extends CustomPainter {
  final InlineSpan text;
  final TextStyle style;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final Color highlightColor;
  final List<TextRange> highlightRanges;
  final int searchRangeCount;
  final Color? searchColor;

  const _RichHighlightPainter({
    required this.text,
    required this.style,
    required this.textAlign,
    required this.textDirection,
    required this.textScaler,
    required this.highlightColor,
    required this.highlightRanges,
    this.searchRangeCount = 0,
    this.searchColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (highlightRanges.isEmpty || size.width <= 0) return;

    final textPainter = TextPainter(
      text: TextSpan(style: style, children: [text]),
      textAlign: textAlign,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: size.width);

    final paint = Paint()..color = highlightColor;
    for (var i = 0; i < highlightRanges.length; i++) {
      final range = highlightRanges[i];
      paint.color = i < searchRangeCount
          ? searchColor ?? highlightColor
          : highlightColor;
      if (range.isCollapsed) continue;
      final boxes = textPainter.getBoxesForSelection(
        TextSelection(baseOffset: range.start, extentOffset: range.end),
      );
      for (final box in boxes) {
        final rect = Rect.fromLTRB(
          box.left - 1,
          box.top + 1,
          box.right + 1,
          box.bottom - 1,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RichHighlightPainter oldDelegate) {
    return text != oldDelegate.text ||
        style != oldDelegate.style ||
        textAlign != oldDelegate.textAlign ||
        textDirection != oldDelegate.textDirection ||
        textScaler != oldDelegate.textScaler ||
        highlightColor != oldDelegate.highlightColor ||
        searchColor != oldDelegate.searchColor ||
        searchRangeCount != oldDelegate.searchRangeCount ||
        !_sameRanges(highlightRanges, oldDelegate.highlightRanges);
  }

  bool _sameRanges(List<TextRange> a, List<TextRange> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].start != b[i].start || a[i].end != b[i].end) return false;
    }
    return true;
  }
}
