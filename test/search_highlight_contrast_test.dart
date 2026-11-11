import 'package:flutter_test/flutter_test.dart';
import 'package:acquiro/theme/app_theme.dart';

void main() {
  test('search backgrounds preserve body, English and all tone contrasts', () {
    for (final colors in [
      AppColors.light,
      AppColors.sepia,
      AppColors.dark,
      AppColors.amoled,
    ]) {
      final background = colors.searchHighlight.computeLuminance();
      final foregrounds = [
        colors.text,
        colors.muted,
        for (var tone = 1; tone <= 5; tone++) colors.toneColor(tone),
      ];
      final ratios = foregrounds.map((color) {
        final foreground = color.computeLuminance();
        return (foreground > background)
            ? (foreground + .05) / (background + .05)
            : (background + .05) / (foreground + .05);
      }).toList();
      for (final ratio in ratios) {
        expect(ratio, greaterThanOrEqualTo(4.5));
      }
      expect(colors.searchHighlight, isNot(colors.highlight));
    }
  });
}
