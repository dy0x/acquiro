import 'package:acquiro/screens/search_screen.dart';
import 'package:acquiro/data/search_results.dart';
import 'package:go_router/go_router.dart';
import "package:acquiro/data/preferences.dart";

import 'package:acquiro/data/definition_panel_controller.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/chinese_pinyin_text.dart';
import 'package:acquiro/widgets/search_match_scope.dart';
import 'package:acquiro/widgets/tappable_chinese_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'result tap encodes reserved characters and navigates to reference',
    (tester) async {
      const query = '神 & love? # + /';
      Uri? destination;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SearchResultsList(
                results: [
                  SearchResultGroup(bookAbbr: 'Gen', chapter: 3, verse: 12),
                ],
                query: query,
                colors: AppColors.light,
                targetLang: TargetLanguage.chineseCUV,
                englishVersion: EnglishBibleVersion.kjv,
              ),
            ),
          ),
          GoRoute(
            path: '/bible/book/:abbr/:chapter/:verse',
            builder: (context, state) {
              destination = state.uri;
              return const Scaffold(body: Text('reader'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      final resultSize = tester.getSize(find.byType(InkWell).first);
      expect(resultSize.width, greaterThanOrEqualTo(44));
      expect(resultSize.height, greaterThanOrEqualTo(44));
      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle();
      expect(find.text('reader'), findsOneWidget);
      expect(destination!.path, '/bible/book/Gen/3/12');
      expect(destination!.queryParameters, {'search': query});
      expect(destination!.fragment, isEmpty);
    },
  );

  for (final pinyin in [false, true]) {
    for (final hold in [false, true]) {
      testWidgets('highlight selection pinyin=$pinyin hold=$hold', (
        tester,
      ) async {
        const entry = DictionaryEntry(
          term: '天地',
          reading: 'tiān dì',
          glosses: ['heaven and earth'],
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildTheme(AppThemeMode.light),
              home: Scaffold(
                body: SearchMatchScope(
                  query: '地',
                  chapter: 1,
                  verse: 2,
                  child: TappableChineseText(
                    segments: const [
                      Segment(text: '神'),
                      Segment(text: '天地', entry: entry),
                    ],
                    colors: AppColors.light,
                    fontSize: 24,
                    fontFamily: 'NotoSansSC',
                    onTap: () {},
                    language: TargetLanguage.chineseCUV,
                    chapter: 1,
                    verse: 2,
                    showPinyin: pinyin,
                    toneColoring: false,
                  ),
                ),
              ),
            ),
          ),
        );
        final rendered = tester.widget<ChinesePinyinText>(
          find.byType(ChinesePinyinText),
        );
        expect(rendered.highlightRanges, const [TextRange(start: 2, end: 3)]);
        expect(rendered.annotations.length, pinyin ? 2 : 0);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.byType(RichText).first,
        );
        final box = paragraph
            .getBoxesForSelection(
              const TextSelection(baseOffset: 2, extentOffset: 3),
            )
            .single;
        final position = paragraph.localToGlobal(box.toRect().center);
        if (hold) {
          final gesture = await tester.startGesture(position);
          await tester.pump(const Duration(milliseconds: 600));
          expect(
            container.read(definitionPanelControllerProvider).selection?.entry,
            same(entry),
          );
          await gesture.up();
        } else {
          await tester.tapAt(position);
          await tester.pump();
          expect(
            container.read(definitionPanelControllerProvider).selection?.entry,
            same(entry),
          );
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      });
    }
  }
  testWidgets('same verse number in another chapter is not highlighted', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: SearchMatchScope(
            query: '神',
            chapter: 1,
            verse: 2,
            child: TappableChineseText(
              segments: const [Segment(text: '神')],
              colors: AppColors.light,
              fontSize: 24,
              fontFamily: 'NotoSansSC',
              onTap: () {},
              language: TargetLanguage.chineseCUV,
              chapter: 2,
              verse: 2,
            ),
          ),
        ),
      ),
    );
    expect(
      tester
          .widget<ChinesePinyinText>(find.byType(ChinesePinyinText))
          .highlightRanges,
      isEmpty,
    );
  });
  testWidgets('another verse in the same chapter is not highlighted', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: SearchMatchScope(
            query: '神',
            chapter: 1,
            verse: 2,
            child: TappableChineseText(
              segments: const [Segment(text: '神')],
              colors: AppColors.light,
              fontSize: 24,
              fontFamily: 'NotoSansSC',
              onTap: () {},
              language: TargetLanguage.chineseCUV,
              chapter: 1,
              verse: 3,
            ),
          ),
        ),
      ),
    );
    expect(
      tester
          .widget<ChinesePinyinText>(find.byType(ChinesePinyinText))
          .highlightRanges,
      isEmpty,
    );
  });
}
