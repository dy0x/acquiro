import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/widgets/paragraph_view.dart';
import 'package:acquiro/models/verse.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:acquiro/widgets/verse_scroll_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget reader(int index) => MaterialApp(
    home: Scaffold(
      body: VerseScrollView(
        itemCount: 80,
        initialIndex: index,
        itemBuilder: (context, i) => SizedBox(
          key: ValueKey('verse-$i'),
          height: i.isEven ? 160 : 45,
          child: Text('Verse ${i + 1}'),
        ),
      ),
    ),
  );

  testWidgets('opens directly at selected verse despite variable row heights', (
    tester,
  ) async {
    await tester.pumpWidget(reader(50));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const ValueKey('verse-50'))).dy, 0);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('verse-50'))).dy,
      greaterThan(0),
    );
    await tester.pumpWidget(reader(12));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const ValueKey('verse-12'))).dy, 0);
  });

  testWidgets('can reach both ends of chapter from selected verse', (
    tester,
  ) async {
    await tester.pumpWidget(reader(2));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.text('Verse 1'), findsOneWidget);
    await tester.pumpWidget(reader(79));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const ValueKey('verse-79'))).dy, 0);
  });
  testWidgets(
    'paragraph reader positions the line containing the selected verse',
    (tester) async {
      final verses = List.generate(
        30,
        (i) => Verse(
          bookAbbr: 'Gen',
          chapter: 1,
          verse: i + 1,
          rawText: '神创造天地。' * 8,
          text: '神创造天地。' * 8,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(AppThemeMode.light),
            home: Scaffold(
              body: ParagraphView(
                targetVerses: verses,
                getSegments: (_) => [],
                hasDictionary: false,
                colors: AppColors.light,
                fontSize: 24,
                fontFamily: 'NotoSansSC',
                language: TargetLanguage.chineseCUV,
                initialVerse: 20,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final rich = find.descendant(
        of: find.byType(ParagraphView),
        matching: find.byType(RichText),
      );
      final paragraph = tester.renderObject<RenderParagraph>(rich);
      final offset = verses
          .take(19)
          .fold<int>(
            0,
            (sum, verse) =>
                sum + '${verse.verse} '.length + verse.text.length + 1,
          );
      final box = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: offset, extentOffset: offset + 2),
          )
          .first;
      final top = paragraph.localToGlobal(Offset(box.left, box.top)).dy;
      expect(top, greaterThanOrEqualTo(0));
      expect(top, lessThan(100));
    },
  );
}
