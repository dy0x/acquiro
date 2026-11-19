import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'data/preferences.dart';
import 'data/transcription_provider.dart';
import 'screens/book_list_screen.dart';
import 'screens/passage_picker_screen.dart';
import 'screens/chapter_grid_screen.dart';
import 'screens/more_screen.dart';
import 'screens/privacy_policy_screen.dart';
import 'screens/ai_api_screen.dart';
import 'screens/listen_screen.dart';
import 'screens/reader_screen.dart';
import 'screens/search_screen.dart';
import 'screens/verse_picker_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/app_shell.dart';
import 'widgets/popup_route_observer.dart';
import 'widgets/sheet_page.dart';
import 'widgets/word_audio_view.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

final _router = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/bible',
  observers: [PopupRouteObserver()],
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          AppShell(navigationShell: navigationShell),
      branches: [
        // ── Bible branch ──────────────────────────────────────────────────
        StatefulShellBranch(
          observers: [PopupRouteObserver()],
          routes: [
            GoRoute(
              path: '/bible',
              builder: (c, s) => const BookListScreen(),
              routes: [
                GoRoute(
                  path: 'passage',
                  // Over the tab bar, as a rounded sheet like the others.
                  parentNavigatorKey: _rootNavigatorKey,
                  pageBuilder: (c, s) => SheetPage(
                    key: s.pageKey,
                    child: PassagePickerScreen(
                      currentBookAbbr: s.uri.queryParameters['book'] ?? 'Gen',
                      currentChapter:
                          int.tryParse(
                            s.uri.queryParameters['chapter'] ?? '',
                          ) ??
                          1,
                      focusBooks: s.uri.queryParameters['focus'] == 'books',
                    ),
                  ),
                ),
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
                              searchQuery: s.uri.queryParameters['search'],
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
          observers: [PopupRouteObserver()],
          routes: [
            GoRoute(path: '/search', builder: (c, s) => const SearchScreen()),
          ],
        ),

        StatefulShellBranch(
          observers: [PopupRouteObserver()],
          routes: [
            GoRoute(
              path: '/listen',
              builder: (c, s) => const ListenScreen(),
              routes: [
                GoRoute(
                  path: 'sessions',
                  builder: (c, s) => const TranscriptHistoryScreen(),
                ),
                GoRoute(
                  path: 'session/:id',
                  builder: (c, s) =>
                      SavedTranscriptScreen(sessionId: s.pathParameters['id']!),
                ),
              ],
            ),
          ],
        ),

        // ── More branch ───────────────────────────────────────────────────
        StatefulShellBranch(
          observers: [PopupRouteObserver()],
          routes: [
            GoRoute(
              path: '/more',
              builder: (c, s) => const MoreScreen(),
              routes: [
                GoRoute(path: 'ai-api', builder: (c, s) => const AiApiScreen()),
                GoRoute(
                  path: 'audio',
                  builder: (c, s) => Scaffold(
                    appBar: AppBar(title: const Text('Audio')),
                    body: const SingleChildScrollView(
                      padding: EdgeInsets.all(20),
                      child: WordAudioView(),
                    ),
                  ),
                ),
                GoRoute(
                  path: 'privacy',
                  builder: (c, s) => const PrivacyPolicyScreen(),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
);

class AcquiroApp extends ConsumerStatefulWidget {
  const AcquiroApp({super.key});

  @override
  ConsumerState<AcquiroApp> createState() => _AcquiroAppState();
}

class _AcquiroAppState extends ConsumerState<AcquiroApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(transcriptionProvider.notifier).refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(appThemeModeProvider);
    final accent = ref.watch(appAccentProvider);
    final isSystem = mode == AppThemeMode.system;
    return MaterialApp.router(
      title: 'Acquiro',
      theme: buildTheme(isSystem ? AppThemeMode.light : mode, accent),
      darkTheme: buildTheme(AppThemeMode.dark, accent),
      themeMode: isSystem ? ThemeMode.system : ThemeMode.light,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }
}
