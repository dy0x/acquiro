import 'package:acquiro/widgets/definition_overlay.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/verse.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/widgets/tappable_chinese_text.dart';
import 'package:acquiro/widgets/paragraph_view.dart';
import 'package:acquiro/widgets/chinese_pinyin_text.dart';
import 'package:acquiro/widgets/settings_sheet.dart';
import 'package:acquiro/widgets/platform_skin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:acquiro/services/chinese_tones.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/chinese_tone_spans.dart';

void main() {
  test('pronunciation aids default to off', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(toneColoringProvider), isFalse);
    expect(container.read(showPinyinProvider), isFalse);
  });

  test('pinyin syllables retain tone marks and align with UTF-16 offsets', () {
    expect(ChineseTones.syllablesForReading('xiāngbǎimù', 3), [
      'xiāng',
      'bǎi',
      'mù',
    ]);
    final annotations = pinyinAnnotations(
      text: '𠀀好，',
      offset: 3,
      colors: AppColors.light,
      toneColoring: false,
      entry: const DictionaryEntry(term: '𠀀好', reading: 'hēhǎo', glosses: []),
    );
    expect(
      annotations.map((item) => (item.range.start, item.range.end)).toList(),
      [(3, 5), (5, 6)],
    );
    expect(annotations.map((item) => item.reading), ['hē', 'hǎo']);
    expect(
      annotations.every((item) => item.color == AppColors.light.muted),
      isTrue,
    );
  });
  test('reads concatenated dictionary pronunciations and neutral tones', () {
    expect(ChineseTones.forReading('xiāngbǎimù', 3), [1, 3, 4]);
    expect(ChineseTones.forReading('yàbólán', 3), [4, 2, 2]);
    expect(ChineseTones.forReading('nǐhao', 2), [3, 5]);
    expect(ChineseTones.forReading('nǚ’ér', 2), [3, 2]);
    expect(ChineseTones.forReading('shàngdì', 2), [4, 4]);
    expect(ChineseTones.forReading('ma1 ma2 ma3 ma4 ma5', 5), [1, 2, 3, 4, 5]);
    expect(ChineseTones.forReading('de0', 1), [5]);
  });

  test(
    'keeps the initial n with nü rather than producing a bare ü syllable',
    () {
      expect(ChineseTones.syllablesForReading('bìnǚ', 2), ['bì', 'nǚ']);
      expect(ChineseTones.syllablesForReading('bì nǚ', 2), ['bì', 'nǚ']);
      expect(ChineseTones.syllablesForReading('érnǚ', 2), ['ér', 'nǚ']);
      expect(ChineseTones.syllablesForReading('lǚè', 2), ['lǚ', 'è']);
      expect(ChineseTones.syllablesForReading('fāng’àn', 2), ['fāng', 'àn']);
      final annotations = pinyinAnnotations(
        text: '婢女',
        offset: 0,
        colors: AppColors.light,
        toneColoring: true,
        entry: const DictionaryEntry(term: '婢女', reading: 'bìnǚ', glosses: []),
      );
      expect(annotations.map((item) => item.reading), ['bì', 'nǚ']);
      expect(annotations.map((item) => item.color), [
        AppColors.light.toneColor(4),
        AppColors.light.toneColor(3),
      ]);
    },
  );

  testWidgets('dictionary popup follows the shared tone toggle', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    addTearDown(WordDefinitionOverlay.hide);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  WordDefinitionOverlay.show(
                    context: context,
                    selection: const ReaderSelection(
                      entry: DictionaryEntry(
                        term: '约定',
                        reading: 'yuēdìng',
                        glosses: ['appoint'],
                      ),
                      selectedText: '约定',
                      verseContext: null,
                      bookAbbr: 'Matt',
                      chapter: 28,
                      verse: 16,
                      language: TargetLanguage.chineseCUV,
                      anchorPosition: Offset(200, 200),
                    ),
                    colors: AppColors.light,
                    fontFamily: 'NotoSansSC',
                    canMovePrevious: false,
                    canMoveNext: false,
                  );
                },
                child: const Text('Lookup'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Lookup'));
    await tester.pumpAndSettle();
    TextSpan headword() =>
        tester.widget<Text>(find.text('约定')).textSpan! as TextSpan;
    expect(headword().children, isNull);
    container.read(toneColoringProvider.notifier).state = true;
    await tester.pump();
    expect(headword().children!.cast<TextSpan>().map((s) => s.style!.color), [
      AppColors.light.toneColor(1),
      AppColors.light.toneColor(4),
    ]);
  });

  testWidgets(
    'dictionary popup scrolls through meanings and opens full entry',
    (tester) async {
      var expanded = false;
      addTearDown(WordDefinitionOverlay.hide);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(AppThemeMode.light),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => WordDefinitionOverlay.show(
                    context: context,
                    selection: const ReaderSelection(
                      entry: DictionaryEntry(
                        term: '那',
                        reading: 'nà',
                        glosses: [
                          'that',
                          'those',
                          'then',
                          'fourth sense',
                          'fifth sense',
                          'sixth sense',
                          'seventh sense',
                          'eighth sense',
                        ],
                        alternatives: [
                          DictionaryEntry(
                            term: '那',
                            reading: 'nā',
                            glosses: ['surname'],
                          ),
                        ],
                      ),
                      selectedText: '那',
                      verseContext: null,
                      language: TargetLanguage.chineseCUV,
                      anchorPosition: Offset(200, 200),
                    ),
                    colors: AppColors.light,
                    fontFamily: 'NotoSansSC',
                    canMovePrevious: false,
                    canMoveNext: false,
                    onExpand: () => expanded = true,
                  ),
                  child: const Text('Lookup'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Lookup'));
      await tester.pumpAndSettle();
      expect(find.text('that'), findsOneWidget);
      expect(find.text('then'), findsOneWidget);
      await tester.drag(find.text('then'), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(find.text('fifth sense'), findsOneWidget);
      expect(find.textContaining('surname'), findsNothing);
      expect(find.text('Full entry'), findsNothing);
      await tester.drag(find.text('fifth sense'), const Offset(0, 150));
      await tester.pumpAndSettle();
      await tester.tap(find.text('那'));
      expect(expanded, isTrue);
    },
  );

  test('accepts ue endings including yue and jue', () {
    expect(ChineseTones.forReading('yuēdìng', 2), [1, 4]);
    expect(ChineseTones.forReading('jué', 1), [2]);
    expect(ChineseTones.forReading('xué', 1), [2]);
    expect(ChineseTones.forReading('zhòng', 1), [4]);
    expect(ChineseTones.forReading('chóng', 1), [2]);
  });

  test('leaves unalignable readings uncoloured', () {
    expect(ChineseTones.forReading('', 2), isNull);
    expect(ChineseTones.forReading('hello', 2), isNull);
    expect(ChineseTones.forReading('nǐhǎo', 1), isNull);
  });

  test('colours each character while preserving punctuation and offsets', () {
    final span = chineseToneSpan(
      text: '你好，',
      entry: const DictionaryEntry(term: '你好', reading: 'nǐhǎo', glosses: []),
      colors: AppColors.light,
    );
    expect(span.toPlainText(), '你好，');
    final children = span.children!.cast<TextSpan>();
    expect(children[0].style?.color, AppColors.light.toneColor(3));
    expect(children[1].style?.color, AppColors.light.toneColor(3));
    expect(children[2].style, isNull);
  });
  testWidgets('both layouts respect the toggle and target language', (
    tester,
  ) async {
    const entry = DictionaryEntry(term: '你好', reading: 'nǐhǎo', glosses: []);
    const segments = [Segment(text: '你好', entry: entry)];
    const verse = Verse(
      bookAbbr: 'Gen',
      chapter: 1,
      verse: 1,
      rawText: '你好',
      text: '你好',
    );
    for (final paragraph in [false, true]) {
      for (final (enabled, pinyin, language) in [
        (true, false, TargetLanguage.chineseCUV),
        (false, false, TargetLanguage.chineseCUV),
        (false, true, TargetLanguage.chineseCUV),
        (true, true, TargetLanguage.chineseCUV),
        (true, true, TargetLanguage.latin),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              toneColoringProvider.overrideWith((ref) => enabled),
              showPinyinProvider.overrideWith((ref) => pinyin),
            ],
            child: MaterialApp(
              theme: buildTheme(AppThemeMode.light),
              home: Scaffold(
                body: paragraph
                    ? ParagraphView(
                        targetVerses: const [verse],
                        getSegments: (_) => segments,
                        hasDictionary: true,
                        colors: AppColors.light,
                        fontSize: 20,
                        fontFamily: 'NotoSansSC',
                        language: language,
                      )
                    : TappableChineseText(
                        segments: segments,
                        colors: AppColors.light,
                        fontSize: 20,
                        fontFamily: 'NotoSansSC',
                        onTap: () {},
                        bookAbbr: 'Gen',
                        chapter: 1,
                        verse: 1,
                        language: language,
                      ),
              ),
            ),
          ),
        );
        final rich = tester.widget<ChinesePinyinText>(
          find.byType(ChinesePinyinText),
        );
        final toneColors = <Color>[];
        void visit(InlineSpan span) {
          if (span is TextSpan) {
            if (span.style?.color == AppColors.light.toneColor(3)) {
              toneColors.add(span.style!.color!);
            }
            for (final child in span.children ?? <InlineSpan>[]) {
              visit(child);
            }
          }
        }

        visit(rich.text);
        expect(
          rich.annotations.map((item) => item.reading).toList(),
          pinyin && language == TargetLanguage.chineseCUV ? ['nǐ', 'hǎo'] : [],
        );
        expect(rich.text.toPlainText(), paragraph ? '1 你好 ' : '你好');
        expect(
          toneColors.length,
          enabled && language == TargetLanguage.chineseCUV ? 2 : 0,
        );
        expect(tester.takeException(), isNull);
      }
    }
  });
  testWidgets('popup settings exposes independent opt-in toggles', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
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
    final pinyinToggle = find.widgetWithText(SkinTile, 'Pinyin');
    final toneToggle = find.widgetWithText(SkinTile, 'Tone colouring');
    await tester.scrollUntilVisible(
      pinyinToggle,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<Switch>(
            find.descendant(of: pinyinToggle, matching: find.byType(Switch)),
          )
          .value,
      isFalse,
    );
    await tester.pumpAndSettle();
    await tester.tap(pinyinToggle);
    await tester.pumpAndSettle();
    expect(container.read(showPinyinProvider), isTrue);
    expect(container.read(toneColoringProvider), isFalse);
    await tester.scrollUntilVisible(
      toneToggle,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Switch>(
            find.descendant(of: toneToggle, matching: find.byType(Switch)),
          )
          .value,
      isFalse,
    );
    await tester.tap(toneToggle);
    await tester.pumpAndSettle();
    expect(container.read(toneColoringProvider), isTrue);
  });
}
