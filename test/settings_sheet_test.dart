import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/reader_guidance.dart';
import 'package:acquiro/widgets/settings_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:acquiro/widgets/platform_skin.dart';

void main() {
  for (final mode in [AppThemeMode.light, AppThemeMode.dark]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('reader settings at $mode and text scale $scale', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildTheme(mode),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => showSettingsSheet(context),
                    child: const Text('Settings'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        expect(find.text('Languages & versions'), findsOneWidget);
        expect(find.byType(SkinGroup), findsWidgets);
        expect(
          tester.getSize(find.byType(SkinTile).first).height,
          greaterThanOrEqualTo(44),
        );
        expect(find.byType(ReaderGuidance), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Blue').hitTestable(),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Blue'));
        await tester.pumpAndSettle();
        expect(container.read(wordsOfJesusModeProvider), WordsOfJesusMode.blue);
        expect(find.textContaining('BSB'), findsNothing);
        expect(
          find.textContaining('Chinese text is not annotated'),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.text('How to read'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        final help = find.widgetWithText(SkinButton, 'How to read');
        expect(tester.getSize(help).height, greaterThanOrEqualTo(44));
        await tester.tap(help);
        await tester.pumpAndSettle();
        expect(find.byType(ReaderGuidance), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('languages open as a page inside the sheet and go back', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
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
    await tester.tap(find.text('Languages & versions'));
    await tester.pumpAndSettle();
    expect(find.text('TARGET LANGUAGE'), findsOneWidget);
    expect(find.text('APPEARANCE'), findsNothing);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('APPEARANCE'), findsOneWidget);
    expect(find.text('TARGET LANGUAGE'), findsNothing);
  });
}
