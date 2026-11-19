import 'package:acquiro/data/bible_repository.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/data/search_history_provider.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/screens/search_screen.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _LoadedBible extends BibleNotifier {
  final BibleRepository bible;
  _LoadedBible(this.bible);

  @override
  Future<BibleRepository> build() async => bible;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BibleRepository bible;

  setUpAll(() async {
    bible = await BibleRepository.load(
      languages: {BibleLanguage.chinese, BibleLanguage.englishKjv},
    );
  });

  Future<ProviderContainer> openSearch(
    WidgetTester tester,
    List<String> history,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        bibleRepositoryProvider.overrideWith(() => _LoadedBible(bible)),
        targetLanguageProvider.overrideWith((_) => TargetLanguage.chineseCUV),
        searchHistoryProvider.overrideWith(
          () => SearchHistoryNotifier(history),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.runAsync(() => container.read(bibleRepositoryProvider.future));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: const SearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets(
    'iOS search targets are 44 points and clear cancels history dwell',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final container = await openSearch(tester, [
        for (var i = 0; i < 12; i++) 'q$i',
      ]);
      for (final label in [
        'q0',
        'Show all recent searches',
        'Clear all recent searches',
      ]) {
        final size = tester.getSize(find.bySemanticsLabel(label));
        expect(size.width, greaterThanOrEqualTo(44));
        expect(size.height, greaterThanOrEqualTo(44));
      }
      for (final label in ['q0', 'Show all recent searches']) {
        final pill = find.descendant(
          of: find.bySemanticsLabel(label),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container && widget.decoration is BoxDecoration,
          ),
        );
        expect(tester.getSize(pill).height, lessThanOrEqualTo(34));
      }
      final target = tester.getRect(find.bySemanticsLabel('q0'));
      await tester.tapAt(Offset(target.center.dx, target.top + 1));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'q0',
      );
      await tester.enterText(find.byType(TextField), '神');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      final clear = find.ancestor(
        of: find.byIcon(CupertinoIcons.xmark_circle_fill),
        matching: find.byType(CupertinoButton),
      );
      expect(tester.getSize(clear).width, greaterThanOrEqualTo(44));
      expect(tester.getSize(clear).height, greaterThanOrEqualTo(44));
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.byType(RecentSearches), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.pump(const Duration(milliseconds: 1500));
      expect(container.read(searchHistoryProvider), isNot(contains('神')));
    },
  );

  testWidgets('empty history keeps the empty state', (tester) async {
    await openSearch(tester, const []);
    expect(find.byType(RecentSearches), findsNothing);
    expect(find.text('搜索当前语言或英文经文'), findsOneWidget);
  });

  testWidgets('tapping a chip searches and moves it to the front', (
    tester,
  ) async {
    final container = await openSearch(tester, const ['神', 'light']);
    expect(find.text('最近搜索'), findsOneWidget);
    await tester.tap(find.text('light'));
    await tester.pumpAndSettle();
    expect(find.byType(RecentSearches), findsNothing);
    expect(find.byType(SearchResultsList), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'light');
    expect(field.controller!.selection.baseOffset, 5);
    expect(container.read(searchHistoryProvider), ['light', '神']);

    await tester.tap(find.byIcon(CupertinoIcons.xmark_circle_fill));
    await tester.pumpAndSettle();
    expect(find.byType(RecentSearches), findsOneWidget);
  });

  testWidgets('submitting records the query', (tester) async {
    final container = await openSearch(tester, const []);
    await tester.enterText(find.byType(TextField), 'zzzqqq');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(container.read(searchHistoryProvider), ['zzzqqq']);
  });

  testWidgets('a search left on screen with results is recorded', (
    tester,
  ) async {
    final container = await openSearch(tester, const []);
    await tester.enterText(find.byType(TextField), '神');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(container.read(searchHistoryProvider), isEmpty);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(container.read(searchHistoryProvider), ['神']);
  });

  testWidgets('expand toggle shows every stored search', (tester) async {
    await openSearch(tester, [for (var i = 0; i < 12; i++) 'q$i']);
    expect(find.text('q7'), findsOneWidget);
    expect(find.text('q8'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Show all recent searches'));
    await tester.pumpAndSettle();
    expect(find.text('q11'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Show fewer recent searches'));
    await tester.pumpAndSettle();
    expect(find.text('q8'), findsNothing);
  });

  testWidgets('long press removes one search', (tester) async {
    final container = await openSearch(tester, const ['a', 'b']);
    expect(
      tester.getSemantics(find.text('a')),
      matchesSemantics(
        label: 'a',
        hint: 'Search again',
        isButton: true,
        hasTapAction: true,
        hasLongPressAction: true,
        customActions: const [
          CustomSemanticsAction(label: 'Remove from recent searches'),
        ],
      ),
    );
    await tester.longPress(find.text('a'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove "a"'));
    await tester.pumpAndSettle();
    expect(container.read(searchHistoryProvider), ['b']);
    expect(find.text('a'), findsNothing);
  });

  testWidgets('clear all asks before wiping history', (tester) async {
    final container = await openSearch(tester, const ['a', 'b']);
    expect(find.bySemanticsLabel('Clear all recent searches'), findsOneWidget);
    await tester.tap(find.byIcon(CupertinoIcons.trash));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(container.read(searchHistoryProvider), ['a', 'b']);
    await tester.tap(find.byIcon(CupertinoIcons.trash));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(container.read(searchHistoryProvider), isEmpty);
    expect(find.text('搜索当前语言或英文经文'), findsOneWidget);
  });
}
