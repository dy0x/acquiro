import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// One character in a copybook (田字格) square: a frame with faint dashed
/// centre lines, drawn in the accent colour.
class CopybookCell extends StatelessWidget {
  final String character;
  final double size;
  final AppColors colors;

  const CopybookCell({
    super.key,
    required this.character,
    required this.size,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CopybookPainter(colors.accent),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: Text(
            character,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontFamily: 'NotoSerifSC',
              fontSize: size * 0.7,
              height: 1,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _CopybookPainter extends CustomPainter {
  final Color color;

  const _CopybookPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final frame = Paint()
      ..color = color.withAlpha(92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawRect(Offset.zero & size, frame);
    // Guides sit well below the strokes so the character reads first.
    final guide = Paint()
      ..color = color.withAlpha(46)
      ..strokeWidth = 0.7;
    void dashed(Offset from, Offset to) {
      const dash = 2.0;
      final length = (to - from).distance;
      final step = (to - from) / length;
      for (var d = 0.0; d < length; d += dash * 2.5) {
        canvas.drawLine(
          from + step * d,
          from + step * (d + dash).clamp(0, length),
          guide,
        );
      }
    }

    final w = size.width, h = size.height;
    dashed(Offset(w / 2, 0), Offset(w / 2, h));
    dashed(Offset(0, h / 2), Offset(w, h / 2));
  }

  @override
  bool shouldRepaint(_CopybookPainter oldDelegate) =>
      oldDelegate.color != color;
}
