import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/platform_skin.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, AppThemeMode mode, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(mode, AppAccent.plum),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void _onPlatform(TargetPlatform platform) {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
}

void main() {
  const platforms = [TargetPlatform.iOS, TargetPlatform.android];
  const modes = [AppThemeMode.light, AppThemeMode.dark];

  for (final platform in platforms) {
    final ios = platform == TargetPlatform.iOS;
    for (final mode in modes) {
      group('${platform.name} ${mode.name}', () {
        testWidgets('SkinPage uses platform navigation and tappable actions', (
          tester,
        ) async {
          _onPlatform(platform);
          var taps = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: buildTheme(mode, AppAccent.plum),
              home: SkinPage(
                title: 'More',
                actions: [
                  IconButton(
                    tooltip: 'Settings',
                    onPressed: () => taps++,
                    icon: const Icon(CupertinoIcons.settings),
                  ),
                ],
                children: const [Text('Content')],
              ),
            ),
          );
          expect(find.text('Content'), findsOneWidget);
          expect(find.byType(AppBar), ios ? findsNothing : findsOneWidget);
          expect(
            find.byType(CupertinoSliverNavigationBar),
            ios ? findsOneWidget : findsNothing,
          );
          if (ios) {
            final bar = tester.widget<CupertinoSliverNavigationBar>(
              find.byType(CupertinoSliverNavigationBar),
            );
            expect(bar.backgroundColor!.a, 1.0);
            expect(bar.backgroundColor!.toARGB32() >> 24, 0xFF);
            // The stock bar retains a disabled filter even with an opaque fill.
            for (final filter in tester.widgetList<BackdropFilter>(
              find.byType(BackdropFilter),
            )) {
              expect(filter.enabled, isFalse);
            }
          }
          await tester.tap(find.byTooltip('Settings'));
          await tester.pumpAndSettle();
          expect(taps, 1);
          expect(tester.takeException(), isNull);
        });

        testWidgets('SkinButton uses the platform button for each style', (
          tester,
        ) async {
          _onPlatform(platform);
          final expected = {
            SkinButtonStyle.filled: ios ? CupertinoButton : FilledButton,
            SkinButtonStyle.tinted: ios ? CupertinoButton : FilledButton,
            SkinButtonStyle.plain: ios ? CupertinoButton : TextButton,
          };
          for (final MapEntry(key: style, value: type) in expected.entries) {
            var taps = 0;
            await _pump(
              tester,
              mode,
              SkinButton(
                style: style,
                icon: CupertinoIcons.play_fill,
                onPressed: () => taps++,
                child: const Text('Go'),
              ),
            );
            expect(find.byType(type), findsOneWidget, reason: '$style');
            expect(
              tester.getSize(find.byType(SkinButton)).height,
              greaterThanOrEqualTo(ios ? 44 : 40),
            );
            await tester.tap(find.text('Go'));
            await tester.pumpAndSettle();
            expect(taps, 1, reason: '$style');
          }
        });

        testWidgets('a disabled SkinButton ignores taps', (tester) async {
          _onPlatform(platform);
          await _pump(
            tester,
            mode,
            const SkinButton(onPressed: null, child: Text('Go')),
          );
          await tester.tap(find.text('Go'), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (ios) {
            expect(
              tester
                  .widget<CupertinoButton>(find.byType(CupertinoButton))
                  .onPressed,
              isNull,
            );
          } else {
            expect(
              tester.widget<FilledButton>(find.byType(FilledButton)).enabled,
              isFalse,
            );
          }
        });

        if (ios) {
          testWidgets('filled SkinButton on iOS is a capsule on the accent', (
            tester,
          ) async {
            _onPlatform(platform);
            await _pump(
              tester,
              mode,
              SkinButton(onPressed: () {}, child: const Text('Go')),
            );
            final colors = AppColors.of(
              tester.element(find.byType(SkinButton)),
            );
            final button = tester.widget<CupertinoButton>(
              find.byType(CupertinoButton),
            );
            expect(button.color, colors.accent);
            expect(button.foregroundColor, colors.background);
            expect(button.borderRadius, BorderRadius.circular(999));
          });
        }

        testWidgets('SkinSpinner uses the platform indicator', (tester) async {
          _onPlatform(platform);
          await _pump(tester, mode, const SkinSpinner(size: 24));
          expect(
            find.byType(CupertinoActivityIndicator),
            ios ? findsOneWidget : findsNothing,
          );
          expect(
            find.byType(CircularProgressIndicator),
            ios ? findsNothing : findsOneWidget,
          );
          expect(tester.getSize(find.byType(SkinSpinner)), const Size(24, 24));
        });

        testWidgets('SkinGroup and SkinTile lay out tappable 44 pt rows', (
          tester,
        ) async {
          _onPlatform(platform);
          var taps = 0;
          var switched = false;
          await _pump(
            tester,
            mode,
            SkinGroup(
              label: 'LIBRARY',
              children: [
                SkinTile(
                  icon: CupertinoIcons.bookmark,
                  label: 'Saved',
                  onTap: () => taps++,
                ),
                SkinTile(
                  icon: CupertinoIcons.sun_max,
                  label: 'Bright',
                  minHeight: 44,
                  trailing: Switch.adaptive(
                    value: switched,
                    onChanged: (value) => switched = value,
                  ),
                ),
              ],
            ),
          );
          expect(find.text('LIBRARY'), findsOneWidget);
          expect(find.byType(Divider), findsOneWidget);
          expect(find.byIcon(CupertinoIcons.chevron_right), findsOneWidget);
          for (final tile in tester.widgetList(find.byType(SkinTile))) {
            expect(
              tester.getSize(find.byWidget(tile)).height,
              greaterThanOrEqualTo(44),
            );
          }
          await tester.tap(find.text('Saved'));
          expect(taps, 1);
          await tester.tap(find.byType(Switch));
          await tester.pumpAndSettle();
          expect(switched, isTrue);
        });
      });
    }
  }
}
