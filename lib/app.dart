import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'data/preferences.dart';
import 'screens/book_list_screen.dart';
import 'screens/chapter_grid_screen.dart';
import 'screens/more_screen.dart';
import 'screens/reader_screen.dart';
import 'screens/search_screen.dart';
import 'screens/verse_picker_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/app_shell.dart';

final _router = GoRouter(
  initialLocation: '/bible',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          AppShell(navigationShell: navigationShell),
      branches: [
        // ── Bible branch ──────────────────────────────────────────────────
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/bible',
              builder: (c, s) => const BookListScreen(),
              routes: [
                GoRoute(
                  path: 'book/:abbr',
                  builder: (c, s) =>
                      ChapterGridScreen(bookAbbr: s.pathParameters['abbr']!),
                  routes: [
                    GoRoute(
                      path: ':chapter',
                      builder: (c, s) => VersePicker(
                        bookAbbr: s.pathParameters['abbr']!,
                        chapter: int.parse(s.pathParameters['chapter']!),
                      ),
                      routes: [
                        GoRoute(
                          path: ':verse',
                          pageBuilder: (c, s) => CustomTransitionPage(
                            key: s.pageKey,
                            child: ReaderScreen(
                              bookAbbr: s.pathParameters['abbr']!,
                              chapter: int.parse(s.pathParameters['chapter']!),
                              initialVerse: int.parse(
                                s.pathParameters['verse']!,
                              ),
                            ),
                            transitionsBuilder:
                                (
                                  context,
                                  animation,
                                  secondaryAnimation,
                                  child,
                                ) {
                                  final offset =
                                      Tween<Offset>(
                                        begin: const Offset(1, 0),
                                        end: Offset.zero,
                                      ).chain(
                                        CurveTween(curve: Curves.easeOutCubic),
                                      );
                                  return SlideTransition(
                                    position: animation.drive(offset),
                                    child: child,
                                  );
                                },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),

        // ── Search branch ─────────────────────────────────────────────────
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/search', builder: (c, s) => const SearchScreen()),
          ],
        ),

        // ── More branch ───────────────────────────────────────────────────
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/more', builder: (c, s) => const MoreScreen()),
          ],
        ),
      ],
    ),
  ],
);

class AcquiroApp extends ConsumerWidget {
  const AcquiroApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appThemeModeProvider);
    final isSystem = mode == AppThemeMode.system;
    return MaterialApp.router(
      title: 'Acquiro',
      theme: buildTheme(isSystem ? AppThemeMode.light : mode),
      darkTheme: buildTheme(AppThemeMode.dark),
      themeMode: isSystem ? ThemeMode.system : ThemeMode.light,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }
}
