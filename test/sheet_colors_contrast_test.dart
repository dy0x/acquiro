import 'package:acquiro/services/glass_presenter.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return la > lb ? (la + .05) / (lb + .05) : (lb + .05) / (la + .05);
}

void main() {
  test('native sheet text and muted text keep 4.5:1 on the sheet and on its '
      'row cards in every theme', () {
    for (final colors in [
      AppColors.light,
      AppColors.sepia,
      AppColors.dark,
      AppColors.amoled,
    ]) {
      final sheet = GlassSheetColors(colors);
      for (final background in [sheet.background, sheet.card]) {
        expect(_contrast(sheet.text, background), greaterThanOrEqualTo(4.5));
        expect(_contrast(sheet.muted, background), greaterThanOrEqualTo(4.5));
      }
      expect(sheet.card, isNot(sheet.background), reason: 'rows stay visible');
    }
  });
}
