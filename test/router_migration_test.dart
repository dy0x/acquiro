import 'package:acquiro/app.dart';
import 'package:acquiro/widgets/popup_route_observer.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('app route table', () {
    final config = appRouter.configuration;

    void expectMatch(String location, String fullPath) {
      final match = config.findMatch(Uri.parse(location));
      expect(match.isError, isFalse, reason: location);
      expect(match.fullPath, fullPath, reason: location);
    }

    test('resolves the reader deep link and passage sheet', () {
      expectMatch('/bible', '/bible');
      expectMatch('/bible/passage?book=Gen&chapter=1', '/bible/passage');
      expectMatch('/bible/book/Gen', '/bible/book/:abbr');
      expectMatch('/bible/book/Gen/1', '/bible/book/:abbr/:chapter');
      expectMatch(
        '/bible/book/Gen/1/3?search=light',
        '/bible/book/:abbr/:chapter/:verse',
      );
      expectMatch('/search', '/search');
      expectMatch('/listen/session/abc', '/listen/session/:id');
      expectMatch('/more/privacy', '/more/privacy');
    });

    test('matches paths case-insensitively, keeping parameter case', () {
      final match = config.findMatch(Uri.parse('/Bible/Book/Gen/1/3'));
      expect(match.isError, isFalse);
      expect(match.fullPath, '/bible/book/:abbr/:chapter/:verse');
      expect(match.pathParameters['abbr'], 'Gen');
    });
  });

  group('pushed routes under material_ui MaterialApp', () {
    late GoRouter router;

    setUp(() {
      popupRouteDepth.value = 0;
      router = GoRouter(
        initialLocation: '/home',
        observers: [PopupRouteObserver()],
        routes: [
          StatefulShellRoute.indexedStack(
            notifyRootObserver: false,
            builder: (context, state, shell) => shell,
            branches: [
              StatefulShellBranch(
                observers: [PopupRouteObserver()],
                routes: [
                  GoRoute(
                    path: '/home',
                    builder: (_, _) => const Text('home'),
                    routes: [
                      GoRoute(
                        path: 'detail',
                        builder: (_, _) => const Text('detail'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      );
    });

    tearDown(() {
      router.dispose();
    });

    testWidgets('builder routes get an iOS page transition with swipe-back', (
      tester,
    ) async {
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      router.go('/home/detail');
      await tester.pumpAndSettle();

      final route = ModalRoute.of(tester.element(find.text('detail')))!;
      expect(route, isA<MaterialRouteTransitionMixin<dynamic>>());
      expect(route.popGestureEnabled, isTrue);

      router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(CupertinoPageTransition), findsWidgets);
      await tester.pumpAndSettle();
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('a branch popup is counted once', (tester) async {
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      showCupertinoModalPopup<void>(
        context: tester.element(find.text('home')),
        useRootNavigator: false,
        builder: (_) => const Text('popup'),
      );
      await tester.pumpAndSettle();
      expect(popupRouteDepth.value, 1);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
