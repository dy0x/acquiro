import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/verse.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/theme/reader_fonts.dart';
import 'package:acquiro/widgets/verse_widget.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildTestApp({
    required bool blurTranslation,
    bool parallelMode = true,
    int chapter = 1,
    String fontFamily = 'NotoSansSC',
    ReaderFontStyle fontStyle = ReaderFontStyle.sans,
  }) {
    return ProviderScope(
      overrides: [
        targetLanguageProvider.overrideWith((ref) => TargetLanguage.chineseCUV),
        englishBibleVersionProvider.overrideWith(
          (ref) => EnglishBibleVersion.kjv,
        ),
        blurTranslationProvider.overrideWith((ref) => blurTranslation),
        fontStyleProvider.overrideWith((ref) => fontStyle),
      ],
      child: MaterialApp(
        theme: buildTheme(AppThemeMode.light),
        home: Scaffold(
          body: VerseWidget(
            targetVerse: Verse(
              bookAbbr: 'Gen',
              chapter: chapter,
              verse: 1,
              rawText: '起初神创造天地',
              text: '起初神创造天地',
            ),
            nativeVerse: const Verse(
              bookAbbr: 'Gen',
              chapter: 1,
              verse: 1,
              rawText: 'In the beginning God created the heaven and the earth.',
              text: 'In the beginning God created the heaven and the earth.',
            ),
            segments: const [Segment(text: '起初神创造天地')],
            tappable: false,
            colors: AppColors.light,
            fontSize: 20,
            fontFamily: fontFamily,
            parallelMode: parallelMode,
          ),
        ),
      ),
    );
  }

  testWidgets('new chapter resets revealed parallel translation', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestApp(blurTranslation: true));
    await tester.tap(
      find.text('In the beginning God created the heaven and the earth.'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ImageFiltered), findsNothing);
    await tester.pumpWidget(buildTestApp(blurTranslation: true, chapter: 2));
    await tester.pumpAndSettle();
    expect(find.byType(ImageFiltered), findsOneWidget);
  });

  testWidgets('parallel translation starts blurred when setting is on', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestApp(blurTranslation: true));

    expect(find.byType(ImageFiltered), findsOneWidget);

    await tester.tap(
      find.text('In the beginning God created the heaven and the earth.'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ImageFiltered), findsNothing);
  });

  testWidgets('parallel translation is unblurred when setting is off', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestApp(blurTranslation: false));

    expect(find.byType(ImageFiltered), findsNothing);
  });
  for (final parallel in [false, true]) {
    testWidgets('English follows the serif setting in a Latin font in '
        '${parallel ? 'parallel' : 'revealed'} mode', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          blurTranslation: false,
          parallelMode: parallel,
          fontFamily: 'NotoSerifSC',
          fontStyle: ReaderFontStyle.serif,
        ),
      );
      if (!parallel) {
        await tester.tap(find.text('起初神创造天地'));
        await tester.pumpAndSettle();
      }
      expect(
        tester
            .widget<Text>(
              find.text(
                'In the beginning God created the heaven and the earth.',
              ),
            )
            .style!
            .fontFamily,
        latinFontFamily(ReaderFontStyle.serif),
      );
    });
    testWidgets(
      'English size changes independently in ${parallel ? 'parallel' : 'revealed'} translation',
      (tester) async {
        await tester.pumpWidget(
          buildTestApp(blurTranslation: false, parallelMode: parallel),
        );
        final chinese = find.text('起初神创造天地');
        if (!parallel) {
          await tester.tap(chinese);
          await tester.pumpAndSettle();
        }
        final english = find.text(
          'In the beginning God created the heaven and the earth.',
        );
        final chineseSize = tester.widget<Text>(chinese).style!.fontSize;
        final container = ProviderScope.containerOf(tester.element(chinese));
        container.read(englishFontSizeProvider.notifier).state = 28;
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(english).style!.fontSize, 28);
        expect(tester.widget<Text>(chinese).style!.fontSize, chineseSize);
      },
    );
  }

  testWidgets('holding the verse number opens a verse action sheet', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestApp(blurTranslation: false));
    await tester.longPress(find.text('1'));
    await tester.pumpAndSettle();

    expect(find.byType(CupertinoActionSheet), findsOneWidget);
    expect(find.textContaining(' 1:1'), findsOneWidget);
    expect(find.text('Pin as tab'), findsOneWidget);
    expect(find.text('Save verse'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoActionSheet), findsNothing);
  });
}
