import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/verse.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/verse_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildTestApp({required bool blurTranslation}) {
    return ProviderScope(
      overrides: [
        targetLanguageProvider.overrideWith((ref) => TargetLanguage.chineseCUV),
        englishBibleVersionProvider.overrideWith(
          (ref) => EnglishBibleVersion.kjv,
        ),
        blurTranslationProvider.overrideWith((ref) => blurTranslation),
      ],
      child: MaterialApp(
        theme: buildTheme(AppThemeMode.light),
        home: Scaffold(
          body: VerseWidget(
            targetVerse: const Verse(
              bookAbbr: 'Gen',
              chapter: 1,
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
            fontFamily: 'NotoSansSC',
            parallelMode: true,
          ),
        ),
      ),
    );
  }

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
}
