import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:acquiro/widgets/search_match_scope.dart';

void main() {
  testWidgets('scope updates query and selected chapter and verse', (
    tester,
  ) async {
    SearchMatchScope? observed;
    Widget page(String query, int chapter, int verse) => MaterialApp(
      home: SearchMatchScope(
        query: query,
        chapter: chapter,
        verse: verse,
        child: Builder(
          builder: (context) {
            observed = SearchMatchScope.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpWidget(page('神', 1, 2));
    expect(observed!.query, '神');
    await tester.pumpWidget(page('God & love?', 2, 1));
    expect(observed!.query, 'God & love?');
    expect(observed!.chapter, 2);
    expect(observed!.verse, 1);
  });

  test('literal case-insensitive matches preserve offsets', () {
    expect(searchMatchRanges('God god GOD', 'god', offset: 3), const [
      TextRange(start: 3, end: 6),
      TextRange(start: 7, end: 10),
      TextRange(start: 11, end: 14),
    ]);
    expect(searchMatchRanges('a.b axb', 'a.b'), const [
      TextRange(start: 0, end: 3),
    ]);
    expect(searchMatchRanges('God', ''), isEmpty);
  });
  testWidgets(
    'English match renders with a highlight and retains complete text',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SearchMatchText(
            text: 'God loved the world',
            query: 'WORLD',
            highlightColor: Colors.yellow,
            style: TextStyle(fontSize: 20),
          ),
        ),
      );
      final text = tester.widget<Text>(find.byType(Text));
      expect(text.textSpan!.toPlainText(), 'God loved the world');
      final spans = (text.textSpan as TextSpan).children!.cast<TextSpan>();
      expect(
        spans
            .where((s) => s.style?.backgroundColor == Colors.yellow)
            .single
            .text,
        'world',
      );
    },
  );
}
