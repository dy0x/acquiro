import 'package:acquiro/data/bible_repository.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/screens/passage_picker_screen.dart';
import 'package:acquiro/screens/reader_screen.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/copybook_cell.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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
    bible = await BibleRepository.load(languages: {BibleLanguage.chinese});
  });

  Future<GoRouter> openPicker(
    WidgetTester tester, {
    String book = 'Gen',
    int chapter = 1,
    AppThemeMode theme = AppThemeMode.light,
    double textScale = 1,
    bool focusBooks = false,
  }) async {
    final router = GoRouter(
      initialLocation: '/start',
      routes: [
        GoRoute(
          path: '/start',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final selection = await context.push<(String, int)>('/picker');
                if (context.mounted && selection != null) {
                  context.go('/bible/book/${selection.$1}/${selection.$2}/1');
                }
              },
              child: const Text('Open picker'),
            ),
          ),
        ),
        GoRoute(
          path: '/picker',
          builder: (_, _) => PassagePickerScreen(
            currentBookAbbr: book,
            currentChapter: chapter,
            focusBooks: focusBooks,
          ),
        ),
        GoRoute(
          path: '/bible/book/:book/:chapter/:verse',
          builder: (_, state) => Scaffold(
            body: Text(
              '${state.pathParameters['book']} ${state.pathParameters['chapter']}:${state.pathParameters['verse']}',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith(() => _LoadedBible(bible)),
          targetLanguageProvider.overrideWith((_) => TargetLanguage.chineseCUV),
        ],
        child: MaterialApp.router(
          theme: buildTheme(theme),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('iOS picker keeps system actions and 44pt chapter targets', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await openPicker(tester);
    final close = find.byTooltip('Close passage picker');
    expect(
      find.descendant(of: close, matching: find.byType(CupertinoButton)),
      findsOneWidget,
    );
    final chapter = find.byKey(const ValueKey('passage-chapter-Gen-1'));
    final size = tester.getSize(chapter);
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
    await tester.tap(chapter);
    await tester.pumpAndSettle();
    expect(find.text('Gen 1:1'), findsOneWidget);
  });

  testWidgets('opens at current book and selects a chapter directly', (
    tester,
  ) async {
    await openPicker(tester, book: 'John', chapter: 3);
    final chapter = find.byKey(const ValueKey('passage-chapter-John-3'));
    expect(chapter.hitTestable(), findsOneWidget);
    expect(
      tester
          .widget<Semantics>(
            find.ancestor(of: chapter, matching: find.byType(Semantics)).first,
          )
          .properties
          .selected,
      isTrue,
    );
    await tester.tap(find.byKey(const ValueKey('passage-chapter-John-2')));
    await tester.pumpAndSettle();
    expect(find.text('John 2:1'), findsOneWidget);
    expect(find.byType(PassagePickerScreen), findsNothing);
  });

  testWidgets('selecting the original chapter after swiping returns to it', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/bible/book/John/1/1',
      routes: [
        GoRoute(
          path: '/bible/book/:book/:chapter/:verse',
          builder: (_, state) => ReaderScreen(
            bookAbbr: state.pathParameters['book']!,
            chapter: int.parse(state.pathParameters['chapter']!),
            initialVerse: int.parse(state.pathParameters['verse']!),
          ),
        ),
        GoRoute(
          path: '/bible/passage',
          builder: (_, state) => PassagePickerScreen(
            currentBookAbbr: state.uri.queryParameters['book']!,
            currentChapter: int.parse(state.uri.queryParameters['chapter']!),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith(() => _LoadedBible(bible)),
          targetLanguageProvider.overrideWith((_) => TargetLanguage.chineseCUV),
        ],
        child: MaterialApp.router(
          theme: buildTheme(AppThemeMode.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pumpAndSettle();
    expectLocation('约翰福音', '2');
    await tester.tap(find.byKey(const ValueKey('reader-chapter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('passage-chapter-John-1')));
    await tester.pumpAndSettle();
    expectLocation('约翰福音', '1');
  });

  testWidgets('every book has a title page, including Genesis', (tester) async {
    final router = GoRouter(
      initialLocation: '/bible/book/Gen/1/1',
      routes: [
        GoRoute(
          path: '/bible/book/:book/:chapter/:verse',
          builder: (_, state) => ReaderScreen(
            bookAbbr: state.pathParameters['book']!,
            chapter: int.parse(state.pathParameters['chapter']!),
            initialVerse: int.parse(state.pathParameters['verse']!),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith(() => _LoadedBible(bible)),
          targetLanguageProvider.overrideWith((_) => TargetLanguage.chineseCUV),
        ],
        child: MaterialApp.router(
          theme: buildTheme(AppThemeMode.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expectLocation('创世记', '1');
    expect(find.text('Genesis'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous chapter'));
    await tester.pumpAndSettle();
    // The title page stays put and names the book; the bar steps aside.
    expect(pillOpacity(tester), 0);
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/bible/book/Gen/1/1',
    );

    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pumpAndSettle();
    expectLocation('创世记', '1');
    expect(pillOpacity(tester), 1);
  });

  testWidgets('swiping back from a title page continues into the '
      'previous book', (tester) async {
    final router = GoRouter(
      initialLocation: '/bible/book/Num/1/1',
      routes: [
        GoRoute(
          path: '/bible/book/:book/:chapter/:verse',
          builder: (_, state) => ReaderScreen(
            bookAbbr: state.pathParameters['book']!,
            chapter: int.parse(state.pathParameters['chapter']!),
            initialVerse: int.parse(state.pathParameters['verse']!),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith(() => _LoadedBible(bible)),
          targetLanguageProvider.overrideWith((_) => TargetLanguage.chineseCUV),
        ],
        child: MaterialApp.router(
          theme: buildTheme(AppThemeMode.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    String path() => router.routerDelegate.currentConfiguration.uri.path;

    await tester.tap(find.byTooltip('Previous chapter'));
    await tester.pumpAndSettle();
    expect(find.text('民数记'), findsWidgets);
    // Swipe across the empty part of the title page, not the controls.
    await tester.flingFrom(const Offset(40, 250), const Offset(500, 0), 1500);
    await tester.pumpAndSettle();
    expect(path(), '/bible/book/Lev/27/1');
    expectLocation('利未记', '27');
    await tester.tap(find.byTooltip('Previous chapter'));
    await tester.pumpAndSettle();
    expectLocation('利未记', '26');
  });

  testWidgets('a title page reached by swiping forward can swipe back', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/bible/book/Lev/27/1',
      routes: [
        GoRoute(
          path: '/bible/book/:book/:chapter/:verse',
          builder: (_, state) => ReaderScreen(
            bookAbbr: state.pathParameters['book']!,
            chapter: int.parse(state.pathParameters['chapter']!),
            initialVerse: int.parse(state.pathParameters['verse']!),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith(() => _LoadedBible(bible)),
          targetLanguageProvider.overrideWith((_) => TargetLanguage.chineseCUV),
        ],
        child: MaterialApp.router(
          theme: buildTheme(AppThemeMode.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    String path() => router.routerDelegate.currentConfiguration.uri.path;
    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pumpAndSettle();
    expect(path(), '/bible/book/Num/0/1');
    await tester.flingFrom(const Offset(40, 250), const Offset(500, 0), 1500);
    await tester.pumpAndSettle();
    expect(path(), '/bible/book/Lev/27/1');
  });

  testWidgets('the chapter count on a title page opens that book', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/bible/book/1Thess/0/1',
      routes: [
        GoRoute(
          path: '/bible/book/:book/:chapter/:verse',
          builder: (_, state) => ReaderScreen(
            bookAbbr: state.pathParameters['book']!,
            chapter: int.parse(state.pathParameters['chapter']!),
            initialVerse: int.parse(state.pathParameters['verse']!),
          ),
        ),
        GoRoute(
          path: '/bible/passage',
          builder: (_, state) => PassagePickerScreen(
            currentBookAbbr: state.uri.queryParameters['book']!,
            currentChapter: int.parse(state.uri.queryParameters['chapter']!),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith(() => _LoadedBible(bible)),
          targetLanguageProvider.overrideWith((_) => TargetLanguage.chineseCUV),
        ],
        child: MaterialApp.router(
          theme: buildTheme(AppThemeMode.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 帖撒罗尼迦前书 has seven characters, so it stands in two columns.
    expect(find.byType(CopybookCell), findsNWidgets(7));
    await tester.tap(find.text('5 chapters'));
    await tester.pumpAndSettle();
    expect(find.byType(PassagePickerScreen), findsOneWidget);
    expect(
      find.byKey(const ValueKey('passage-chapter-1Thess-1')),
      findsOneWidget,
    );
  });

  testWidgets('the book list shows pinyin and finds books by toneless '
      'pinyin', (tester) async {
    await openPicker(tester, book: 'Num', chapter: 6, focusBooks: true);
    // Opened from the book button, no book is expanded.
    expect(find.byKey(const ValueKey('passage-chapter-Num-6')), findsNothing);
    expect(find.text('mínshùjì'), findsOneWidget);
    expect(find.text('Numbers'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'chuang shi');
    await tester.pumpAndSettle();
    expect(find.text('chuàngshìjì'), findsOneWidget);
    expect(find.text('mínshùjì'), findsNothing);
  });

  testWidgets('opening a book below the open one shows its heading under '
      'the search field', (tester) async {
    await openPicker(tester, book: 'Exod', chapter: 1);
    await tester.tap(find.byKey(const ValueKey('passage-book-Num')));
    await tester.pumpAndSettle();
    final listTop = tester.getTopLeft(find.byType(SingleChildScrollView)).dy;
    final heading = tester.getTopLeft(
      find.byKey(const ValueKey('passage-book-Num')),
    );
    expect(heading.dy, moreOrLessEquals(listTop, epsilon: 1));
    expect(
      find.byKey(const ValueKey('passage-chapter-Num-1')).hitTestable(),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('passage-chapter-Exod-1')), findsNothing);
  });

  testWidgets('closing the picker preserves the reading location', (
    tester,
  ) async {
    final router = await openPicker(tester);
    router.go('/bible/book/Gen/3/7');
    await tester.pumpAndSettle();
    router.push('/picker');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close passage picker'));
    await tester.pumpAndSettle();
    expect(find.text('Gen 3:7'), findsOneWidget);
  });

  testWidgets(
    'search accepts local names and abbreviations and recovers empty results',
    (tester) async {
      await openPicker(tester);
      await tester.enterText(find.byType(TextField), '  jOhN  ');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('passage-book-John')), findsOneWidget);
      expect(find.byKey(const ValueKey('passage-book-Gen')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('passage-book-John')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('passage-chapter-John-21')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('passage-chapter-John-22')),
        findsNothing,
      );

      await tester.enterText(find.byType(TextField), '创世');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('passage-book-Gen')), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Exod');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('passage-book-Exod')), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'no such book');
      await tester.pumpAndSettle();
      expect(find.textContaining('No books found.'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear book search'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('passage-book-Gen')), findsOneWidget);
      expect(find.textContaining('No books found.'), findsNothing);
    },
  );

  for (final theme in AppThemeMode.values.where(
    (mode) => mode != AppThemeMode.system,
  )) {
    testWidgets('chapter picker fits narrow large text in ${theme.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openPicker(tester, theme: theme, textScale: 2);
      expect(
        find.byKey(const ValueKey('passage-chapter-Gen-1')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

void expectLocation(String book, String chapter) {
  expect(
    find.descendant(
      of: find.byKey(const ValueKey('reader-book-button')),
      matching: find.text(book),
    ),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: find.byKey(const ValueKey('reader-chapter-button')),
      matching: find.text(chapter),
    ),
    findsOneWidget,
  );
}

double pillOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('reader-book-button')),
            matching: find.byType(AnimatedOpacity),
          )
          .first,
    )
    .opacity;
