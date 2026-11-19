import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/settings_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('every accent keeps text contrast on every reading theme', () {
    for (final mode in AppThemeMode.values.where(
      (mode) => mode != AppThemeMode.system,
    )) {
      final page = AppColors.forMode(mode).background;
      for (final accent in AppAccent.values) {
        final colour = AppColors.accentFor(accent, mode);
        expect(
          _contrast(colour, page),
          greaterThanOrEqualTo(4.5),
          reason: '$accent on $mode',
        );
      }
    }
  });

  testWidgets('teal is the default accent and the picker changes it', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(appAccentProvider), AppAccent.teal);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light, AppAccent.teal),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showSettingsSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Plum').hitTestable(),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Plum'));
    await tester.pump();
    expect(container.read(appAccentProvider), AppAccent.plum);
    await tester.scrollUntilVisible(
      find.text('Auto'),
      -80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Auto'), findsOneWidget);
  });
}
