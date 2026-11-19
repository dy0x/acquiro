import 'package:acquiro/widgets/chapter_swipe.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'vertical and diagonal scrolling stay in chapter; horizontal swipes turn pages',
    (tester) async {
      final pages = PageController();
      var settledCount = 0;
      final scroll = ScrollController();
      addTearDown(pages.dispose);
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChapterSwipe(
              controller: pages,
              onSettled: () => settledCount++,
              child: PageView(
                controller: pages,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  ListView(
                    controller: scroll,
                    children: List.generate(
                      100,
                      (i) => SizedBox(height: 50, child: Text('$i')),
                    ),
                  ),
                  const Center(child: Text('Chapter 2')),
                ],
              ),
            ),
          ),
        ),
      );
      for (final delta in [const Offset(0, -250), const Offset(-90, -250)]) {
        await tester.drag(find.byType(ListView), delta);
        await tester.pumpAndSettle();
        expect(pages.page, 0);
        expect(scroll.offset, greaterThan(0));
      }
      final gesture = await tester.startGesture(const Offset(700, 300));
      for (var i = 0; i < 12; i++) {
        await gesture.moveBy(const Offset(-50, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(pages.page, greaterThan(0.5));
      expect(settledCount, 0);
      await gesture.up();
      await tester.pump();
      expect(settledCount, 0);
      await tester.pumpAndSettle();
      expect(pages.page, 1);
      expect(settledCount, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
