import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'data/preferences.dart';
import 'screens/book_list_screen.dart';
import 'screens/chapter_grid_screen.dart';
import 'screens/verse_picker_screen.dart';
import 'screens/reader_screen.dart';
import 'theme/app_theme.dart';

final _router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const BookListScreen(),
    ),
    GoRoute(
      path: '/book/:abbr',
      builder: (context, state) => ChapterGridScreen(
        bookAbbr: state.pathParameters['abbr']!,
      ),
    ),
    GoRoute(
      path: '/book/:abbr/:chapter',
      builder: (context, state) => VersePicker(
        bookAbbr: state.pathParameters['abbr']!,
        chapter: int.parse(state.pathParameters['chapter']!),
      ),
    ),
    GoRoute(
      path: '/book/:abbr/:chapter/:verse',
      builder: (context, state) => ReaderScreen(
        bookAbbr: state.pathParameters['abbr']!,
        chapter: int.parse(state.pathParameters['chapter']!),
        initialVerse: int.parse(state.pathParameters['verse']!),
      ),
    ),
  ],
);

class AcquiroApp extends ConsumerWidget {
  const AcquiroApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(appThemeModeProvider);
    return MaterialApp.router(
      title: 'Acquiro',
      theme: buildTheme(themeMode),
      themeMode: ThemeMode.light,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }
}
