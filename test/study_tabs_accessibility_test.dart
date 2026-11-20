import 'dart:ui' show Tristate;

import 'package:acquiro/data/reader_bookmarks_provider.dart';
import 'package:acquiro/models/reader_bookmark.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/study_tabs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pinned tab has separate named open and remove actions', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const bookmark = ReaderBookmark(bookAbbr: 'Gen', chapter: 1, verse: 2);
    var opened = 0;
    var removed = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: StudyTabs(
              bookmarks: const [bookmark],
              colors: AppColors.light,
              currentBookAbbr: 'Gen',
              currentChapter: 1,
              onTap: (_) => opened++,
              onRemove: (_) => removed++,
              onReorder: (_, _) {},
            ),
          ),
        ),
      ),
    );
    final open = find.bySemanticsLabel(RegExp('Open pinned tab,'));
    final remove = find.bySemanticsLabel(RegExp('Remove pinned tab,'));
    expect(open, findsOneWidget);
    expect(remove, findsOneWidget);
    final node = tester.getSemantics(open);
    expect(node.getSemanticsData().flagsCollection.isSelected, Tristate.isTrue);
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.tap,
        viewId: tester.view.viewId,
        nodeId: node.id,
      ),
    );
    await tester.pump();
    expect(opened, 1);
    expect(
      tester.getSize(find.byType(IconButton)).shortestSide,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(find.byType(IconButton));
    expect(removed, 1);
    expect(opened, 1);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  test('a removed pinned tab can be restored in place', () {
    const a = ReaderBookmark(bookAbbr: 'Gen', chapter: 1, verse: 1);
    const b = ReaderBookmark(bookAbbr: 'Exo', chapter: 2, verse: 1);
    const c = ReaderBookmark(bookAbbr: 'Lev', chapter: 3, verse: 1);
    final tabs = ReaderBookmarksNotifier([a, b, c]);
    tabs.remove(b);
    tabs.restore(b, 1);
    expect(tabs.state, [a, b, c]);
    tabs.restore(b, 0);
    expect(tabs.state, [a, b, c]);
  });
}
