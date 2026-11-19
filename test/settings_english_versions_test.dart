import 'package:acquiro/data/bible_repository.dart';
import 'package:acquiro/data/dictionary_repository.dart';
import 'package:acquiro/screens/reader_screen.dart';
import 'package:acquiro/widgets/verse_widget.dart';
import 'package:go_router/go_router.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/settings_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('expanded English stays visible when translations change', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [segmentationServiceProvider.overrideWith((ref) => null)],
    );
    addTearDown(container.dispose);
    await tester.runAsync(() => container.read(bibleRepositoryProvider.future));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const ReaderScreen(bookAbbr: 'Gen', chapter: 1),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: buildTheme(AppThemeMode.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final verse = tester.widget<VerseWidget>(find.byType(VerseWidget).first);
    await tester.tap(find.text(verse.targetVerse.text).first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'In the beginning God created the heaven and the earth.',
      ),
      findsOneWidget,
    );
    await tester.runAsync(() async {
      container.read(englishBibleVersionsProvider.notifier).state = [
        EnglishBibleVersion.kjv,
        EnglishBibleVersion.bsb,
      ];
      await container.read(bibleRepositoryProvider.future);
    });
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'In the beginning God created the heavens and the earth.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'English version selection keeps row positions when settings reopen',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(AppThemeMode.light),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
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
      await tester.scrollUntilVisible(
        find.text('Languages & versions').hitTestable(),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Languages & versions'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('American Standard Version'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('American Standard Version'));
      await tester.pumpAndSettle();
      expect(container.read(englishBibleVersionsProvider), [
        EnglishBibleVersion.kjv,
        EnglishBibleVersion.asv,
      ]);
      final order = container.read(englishBibleVersionOrderProvider);
      expect(order, EnglishBibleVersion.values);
      Navigator.of(
        tester.element(find.text('American Standard Version')),
      ).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Languages & versions').hitTestable(),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Languages & versions'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('American Standard Version'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(container.read(englishBibleVersionOrderProvider), order);
      final list = tester.widget<ReorderableListView>(
        find.byType(ReorderableListView),
      );
      final first =
          list.itemBuilder(tester.element(find.byType(ReorderableListView)), 0)
              as ListTile;
      expect((first.title as Text).data, 'King James Version');
      expect(tester.takeException(), isNull);
    },
  );
}
