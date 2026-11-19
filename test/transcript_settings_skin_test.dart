import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/platform_skin.dart';
import 'package:acquiro/widgets/transcript_settings_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('iOS grouped transcript rows retain toggle and size actions', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: const Scaffold(body: TranscriptSettingsSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SkinGroup), findsOneWidget);
    final before = container.read(transcriptShowPinyinProvider);
    await tester.tap(find.text('Pinyin'));
    await tester.pump();
    expect(container.read(transcriptShowPinyinProvider), !before);
    final size = container.read(transcriptFontSizeProvider);
    await tester.tap(find.byTooltip('Increase Chinese font size'));
    await tester.pump();
    expect(container.read(transcriptFontSizeProvider), size + 2);
    for (final control in find.byType(IconButton).evaluate()) {
      final target = tester.getSize(find.byWidget(control.widget));
      expect(target.width, greaterThanOrEqualTo(44));
      expect(target.height, greaterThanOrEqualTo(44));
    }
    expect(tester.takeException(), isNull);
  });
}
