import 'package:acquiro/models/reader_bookmark.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/study_tabs.dart';
import 'package:flutter/material.dart';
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
    expect(node.getSemanticsData().hasFlag(SemanticsFlag.isSelected), isTrue);
    tester.binding.pipelineOwner.semanticsOwner!.performAction(
      node.id,
      SemanticsAction.tap,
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
}
