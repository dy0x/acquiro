import 'dart:io';
import 'package:acquiro/data/kjv_parser.dart';
import 'package:acquiro/data/kjv_words_data.dart';
import 'package:acquiro/models/verse.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/widgets/verse_widget.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:acquiro/main.dart' show PrefsObserver;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:acquiro/data/bsb_parser.dart';
import 'package:acquiro/data/bsb_words_data.dart';
import 'package:acquiro/data/words_of_jesus.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/search_match_scope.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final parallel in [true, false]) {
    for (final mode in WordsOfJesusMode.values) {
      testWidgets('reader BSB and KJV use ${mode.name}, parallel=$parallel', (
        tester,
      ) async {
        final text = bsbWordsData['Matt 5:48']![0] as String;
        final verse = Verse(
          bookAbbr: 'Matt',
          chapter: 5,
          verse: 48,
          rawText: text,
          text: text,
        );
        final kjvText = kjvWordsData['Matt 5:48']![0] as String;
        final kjv = Verse(
          bookAbbr: 'Matt',
          chapter: 5,
          verse: 48,
          rawText: kjvText,
          text: kjvText,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [wordsOfJesusModeProvider.overrideWith((ref) => mode)],
            child: MaterialApp(
              theme: buildTheme(AppThemeMode.light),
              home: Scaffold(
                body: VerseWidget(
                  targetVerse: verse,
                  nativeTranslations: {
                    EnglishBibleVersion.bsb: verse,
                    EnglishBibleVersion.kjv: kjv,
                  },
                  segments: [Segment(text: text)],
                  tappable: false,
                  colors: AppColors.light,
                  fontSize: 20,
                  fontFamily: 'Roboto',
                  parallelMode: parallel,
                ),
              ),
            ),
          ),
        );
        if (!parallel) {
          await tester.tapAt(tester.getCenter(find.text('48')));
          await tester.pumpAndSettle();
        }
        final rows = tester
            .widgetList<SearchMatchText>(find.byType(SearchMatchText))
            .toList();
        expect(rows.length, 2);
        expect(rows.first.speechRanges, isNotEmpty);
        expect(
          rows.first.speechColor,
          wordsOfJesusColor(mode, Brightness.light),
        );
        expect(rows.last.speechRanges, isNotEmpty);
        expect(
          rows.last.speechColor,
          wordsOfJesusColor(mode, Brightness.light),
        );
        final offset = parallel ? 0 : 'KJV · '.length;
        expect(
          rows.last.speechRanges.first.start,
          kjvSpeechRanges(kjv).first.start + offset,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
  test('KJV annotations match every bundled verse and guard changes', () {
    final verses = {
      for (final book in KjvParser.parse(
        File('assets/data/kjv.txt').readAsStringSync(),
      ).values)
        for (final v in book) '${v.bookAbbr} ${v.chapter}:${v.verse}': v,
    };
    expect(verses.length, 31102);
    expect(kjvWordsData.length, 2026);
    for (final entry in kjvWordsData.entries) {
      final v = verses[entry.key]!;
      expect(entry.value[0], v.text, reason: entry.key);
      final ranges = kjvSpeechRanges(v);
      expect(ranges, isNotEmpty);
      var end = 0;
      for (final r in ranges) {
        expect(r.start, greaterThanOrEqualTo(end));
        expect(r.end, greaterThan(r.start));
        expect(r.end, lessThanOrEqualTo(v.text.length));
        end = r.end;
      }
      expect(
        kjvSpeechRanges(
          Verse(
            bookAbbr: v.bookAbbr,
            chapter: v.chapter,
            verse: v.verse,
            rawText: v.text,
            text: '${v.text} changed',
          ),
        ),
        isEmpty,
      );
    }
    final mixed = verses['Matt 3:15']!;
    final range = kjvSpeechRanges(mixed).single;
    expect(
      mixed.text.substring(range.start, range.end),
      'Suffer it to be so now: for thus it becometh us to fulfil all righteousness.',
    );
    expect(kjvSpeechRanges(verses['Matt 5:2']), isEmpty);
    expect(kjvSpeechRanges(verses['Matt 5:3']), isNotEmpty);
    expect(kjvSpeechRanges(null), isEmpty);
  });
  test('observer persists every speech mode and restores it', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(observers: [PrefsObserver(prefs)]);
    addTearDown(container.dispose);
    container.read(wordsOfJesusModeProvider);
    for (final mode in [
      WordsOfJesusMode.red,
      WordsOfJesusMode.blue,
      WordsOfJesusMode.off,
    ]) {
      container.read(wordsOfJesusModeProvider.notifier).state = mode;
      expect(prefs.getString('wordsOfJesusMode'), mode.name);
      expect(loadWordsOfJesusMode(prefs.getString('wordsOfJesusMode')), mode);
    }
  });
  test('all speech annotations match bundled verses and valid boundaries', () {
    final verses = {
      for (final book in BsbParser.parse(
        File('assets/data/bsb.txt').readAsStringSync(),
      ).values)
        for (final v in book) '${v.bookAbbr} ${v.chapter}:${v.verse}': v,
    };
    expect(bsbWordsData.length, 2047);
    for (final entry in bsbWordsData.entries) {
      final verse = verses[entry.key]!;
      expect(entry.value[0], verse.text, reason: entry.key);
      final ranges = bsbSpeechRanges(verse);
      expect(ranges, isNotEmpty);
      var end = 0;
      for (final r in ranges) {
        expect(r.start, greaterThanOrEqualTo(end));
        expect(r.end, greaterThan(r.start));
        expect(r.end, lessThanOrEqualTo(verse.text.length));
        end = r.end;
      }
    }
    final mixed = verses['John 1:38']!;
    expect(bsbSpeechRanges(mixed).first.start, greaterThan(0));
  });
  test('missing or changed verses fail closed', () {
    expect(bsbSpeechRanges(null), isEmpty);
    const changed = Verse(
      bookAbbr: 'Matt',
      chapter: 5,
      verse: 48,
      rawText: 'different',
      text: 'different',
    );
    expect(bsbSpeechRanges(changed), isEmpty);
    const narration = Verse(
      bookAbbr: 'Gen',
      chapter: 1,
      verse: 1,
      rawText: '',
      text: 'In the beginning',
    );
    expect(bsbSpeechRanges(narration), isEmpty);
  });
  test('preference names round trip and unknown values default off', () {
    for (final mode in WordsOfJesusMode.values) {
      expect(loadWordsOfJesusMode(mode.name), mode);
    }
    expect(loadWordsOfJesusMode(null), WordsOfJesusMode.off);
    expect(loadWordsOfJesusMode('invalid'), WordsOfJesusMode.off);
  });
  test('speech colors meet AA contrast on reader surfaces in all themes', () {
    for (final theme in [
      AppThemeMode.light,
      AppThemeMode.sepia,
      AppThemeMode.dark,
      AppThemeMode.amoled,
    ]) {
      final colors = AppColors.forMode(theme);
      final brightness =
          theme == AppThemeMode.dark || theme == AppThemeMode.amoled
          ? Brightness.dark
          : Brightness.light;
      for (final mode in [WordsOfJesusMode.red, WordsOfJesusMode.blue]) {
        final l = wordsOfJesusColor(mode, brightness)!.computeLuminance();
        for (final bg in [colors.background, colors.surface]) {
          final b = bg.computeLuminance();
          expect(
            ((l > b ? l : b) + .05) / ((l < b ? l : b) + .05),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
      expect(wordsOfJesusColor(WordsOfJesusMode.off, brightness), isNull);
    }
  });
  testWidgets(
    'search highlighting and speech coloring compose without changing text',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SearchMatchText(
            text: 'He said: Come.',
            query: 'Come',
            highlightColor: Colors.yellow,
            style: TextStyle(color: Colors.black),
            speechRanges: [TextRange(start: 9, end: 14)],
            speechColor: Colors.red,
          ),
        ),
      );
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      expect(span.toPlainText(), 'He said: Come.');
      final highlighted = span.children!.whereType<TextSpan>().firstWhere(
        (s) => s.text == 'Come',
      );
      expect(highlighted.style!.color, Colors.red);
      expect(highlighted.style!.backgroundColor, Colors.yellow);
    },
  );
}
