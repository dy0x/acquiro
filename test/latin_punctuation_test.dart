import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/verse.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/theme/reader_fonts.dart';
import 'package:acquiro/widgets/verse_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _english = 'Jacob’s “sons” • rested…';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Chinese fonts set Western punctuation a full character wide, '
      'which is why other languages avoid them', () async {
    final loader = FontLoader('NotoSansSC')
      ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf'));
    await loader.load();
    for (final character in ['’', '“', '•', '…', '·']) {
      final painter = TextPainter(
        text: TextSpan(
          text: character,
          style: const TextStyle(fontFamily: 'NotoSansSC', fontSize: 100),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(painter.width, closeTo(100, 1), reason: character);
      painter.dispose();
    }
  });

  test('only Chinese reading text uses the Noto SC fonts', () {
    for (final style in ReaderFontStyle.values) {
      for (final language in TargetLanguage.values) {
        final family = readerFontFamily(language, style);
        expect(
          family.startsWith('Noto'),
          language == TargetLanguage.chineseCUV,
          reason: '$language $style → $family',
        );
      }
      expect(latinFontFamily(style).startsWith('Noto'), isFalse);
      expect(latinFontFallback(style).any((f) => f.startsWith('Noto')), false);
    }
  });

  for (final style in ReaderFontStyle.values) {
    for (final parallel in [true, false]) {
      testWidgets('English translations avoid the Chinese fonts '
          '(${style.name}, parallel=$parallel)', (tester) async {
        const chinese = '起初神创造天地。';
        Verse verse(String text) => Verse(
          bookAbbr: 'Gen',
          chapter: 1,
          verse: 1,
          rawText: text,
          text: text,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [fontStyleProvider.overrideWith((_) => style)],
            child: MaterialApp(
              theme: buildTheme(AppThemeMode.light),
              home: Scaffold(
                body: VerseWidget(
                  targetVerse: verse(chinese),
                  nativeTranslations: {
                    EnglishBibleVersion.kjv: verse(_english),
                  },
                  segments: const [Segment(text: chinese)],
                  tappable: true,
                  colors: AppColors.light,
                  fontSize: 20,
                  fontFamily: chineseFontFamily(style),
                  parallelMode: parallel,
                ),
              ),
            ),
          ),
        );
        if (!parallel) {
          await tester.tap(find.text(chinese));
          await tester.pumpAndSettle();
        }
        final english = tester
            .widgetList<RichText>(find.byType(RichText))
            .where((text) => text.text.toPlainText().contains(_english))
            .toList();
        expect(english, isNotEmpty);
        for (final text in english) {
          expect(text.text.style?.fontFamily, latinFontFamily(style));
        }
      });
    }
  }
}
