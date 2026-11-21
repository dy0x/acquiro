import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:acquiro/data/definition_panel_controller.dart';
import 'package:acquiro/data/transcription_provider.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/app_shell.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:acquiro/widgets/native_tab_bar.dart';
import 'package:acquiro/widgets/reader_chrome_slide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'transcription_provider_test.dart'
    show FakeTranscriptionService, sessionMap;

class _RecordingService extends FakeTranscriptionService {
  int stopCalls = 0;
  _RecordingService() {
    snapshot = {'state': 'recording', 'session': sessionMap()};
  }
  @override
  Future<Map<dynamic, dynamic>> stopSession() {
    stopCalls++;
    return super.stopSession();
  }
}

void main() {
  GoRouter router(String initialLocation) => GoRouter(
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/bible',
                builder: (_, _) => const Center(child: Text('Bible home')),
                routes: [
                  GoRoute(
                    path: 'book/:book/:chapter/:verse',
                    builder: (_, _) =>
                        const Center(child: Text('Bible reader')),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                builder: (_, _) => const Center(child: Text('Search home')),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/listen',
                builder: (_, _) => const Center(child: Text('Live transcript')),
                routes: [
                  GoRoute(
                    path: 'sessions',
                    builder: (_, _) =>
                        const Center(child: Text('Transcript history')),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/more',
                builder: (_, _) => const Center(child: Text('More home')),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  Future<void> mount(
    WidgetTester tester,
    GoRouter navigation,
    _RecordingService service,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [transcriptionServiceProvider.overrideWithValue(service)],
        child: MaterialApp.router(
          theme: buildTheme(AppThemeMode.light),
          routerConfig: navigation,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('iOS recording capsule returns to Listen and stops recording', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final service = _RecordingService();
    final navigation = router('/bible');
    addTearDown(service.stream.close);
    addTearDown(navigation.dispose);
    await mount(tester, navigation, service);
    expect(find.byType(ListTile), findsNothing);
    final stop = find.ancestor(
      of: find.byIcon(CupertinoIcons.stop_fill),
      matching: find.byType(CupertinoButton),
    );
    expect(tester.getSize(stop).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(stop).height, greaterThanOrEqualTo(44));
    await tester.tap(find.text('Return to transcript'));
    await tester.pumpAndSettle();
    expect(navigation.routeInformationProvider.value.uri.path, '/listen');
    expect(find.text('Return to transcript'), findsNothing);
    expect(service.stopCalls, 0);
    navigation.go('/bible');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Stop and save transcript'));
    await tester.pumpAndSettle();
    expect(service.stopCalls, 1);
    expect(find.text('Return to transcript'), findsNothing);
  });

  testWidgets(
    'iOS reserves Listen space and slides reader tabs on vertical drag',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final channels = <MethodChannel>[];
      final visibilityUpdates = <bool>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final id = (call.arguments as Map)['id'];
          final channel = MethodChannel('acquiro/native-tab-bar/$id');
          channels.add(channel);
          messenger.setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'update') {
              visibilityUpdates.add((call.arguments as Map)['hidden'] as bool);
            }
            return null;
          });
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
        for (final channel in channels) {
          messenger.setMockMethodCallHandler(channel, null);
        }
      });
      final service = _RecordingService()..snapshot = {'state': 'idle'};
      final navigation = router('/listen');
      addTearDown(service.stream.close);
      addTearDown(navigation.dispose);
      await mount(tester, navigation, service);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).extendBody,
        isFalse,
      );
      navigation.go('/bible');
      await tester.pumpAndSettle();
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).extendBody,
        isFalse,
      );
      navigation.go('/bible/book/John/3/16');
      await tester.pumpAndSettle();
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).extendBody, isTrue);
      expect(find.byType(NativeTabBar), findsOneWidget);
      final context = tester.element(find.text('Bible reader'));
      final controller = ProviderScope.containerOf(
        context,
      ).read(definitionPanelControllerProvider.notifier);
      final tabState = tester.state(find.byType(NativeTabBar));
      controller.setSelectionContext(
        DefinitionSelectionContext(
          selections: [
            ReaderSelection(
              entry: DictionaryEntry(
                term: '神',
                reading: 'shén',
                glosses: ['God'],
              ),
              selectedText: '神',
              verseContext: '神爱世人',
              bookAbbr: 'John',
              chapter: 3,
              verse: 16,
              language: TargetLanguage.chineseCUV,
              anchorPosition: Offset.zero,
            ),
          ],
          selectedIndex: 0,
        ),
      );
      controller.openPanel();
      await tester.pumpAndSettle();
      expect(visibilityUpdates.last, isTrue);
      expect(tester.state(find.byType(NativeTabBar)), same(tabState));
      controller.closePanel();
      await tester.pumpAndSettle();
      expect(visibilityUpdates.last, isFalse);
      expect(tester.state(find.byType(NativeTabBar)), same(tabState));
      void scroll(double delta) {
        ScrollUpdateNotification(
          metrics: FixedScrollMetrics(
            minScrollExtent: 0,
            maxScrollExtent: 1000,
            pixels: 100,
            viewportDimension: 500,
            axisDirection: AxisDirection.down,
            devicePixelRatio: 1,
          ),
          context: context,
          scrollDelta: delta,
          dragDetails: DragUpdateDetails(globalPosition: Offset.zero),
        ).dispatch(context);
      }

      scroll(20);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ReaderChromeSlide>(find.byType(ReaderChromeSlide)).hidden,
        isTrue,
      );
      scroll(-20);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ReaderChromeSlide>(find.byType(ReaderChromeSlide)).hidden,
        isFalse,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('changing tabs preserves recording without calling stop', (
    tester,
  ) async {
    final service = _RecordingService();
    final navigation = router('/bible');
    addTearDown(service.stream.close);
    addTearDown(navigation.dispose);
    await mount(tester, navigation, service);
    expect(find.text('Return to transcript'), findsOneWidget);
    await tester.tap(find.text('Listen'));
    await tester.pumpAndSettle();
    expect(find.text('Live transcript'), findsOneWidget);
    expect(find.text('Return to transcript'), findsNothing);
    await tester.tap(find.text('Bible'));
    await tester.pumpAndSettle();
    expect(find.text('Bible home'), findsOneWidget);
    expect(find.text('Listening'), findsOneWidget);
    expect(service.stopCalls, 0);
  });

  testWidgets(
    'reader keeps recording banner while nav hides and returns to live root',
    (tester) async {
      final service = _RecordingService();
      final navigation = router('/listen/sessions');
      addTearDown(service.stream.close);
      addTearDown(navigation.dispose);
      await mount(tester, navigation, service);
      expect(find.text('Transcript history'), findsOneWidget);
      navigation.go('/bible/book/John/3/16');
      await tester.pumpAndSettle();
      expect(find.text('Bible reader'), findsOneWidget);
      expect(find.text('Bible'), findsNothing);
      expect(find.text('Listen'), findsNothing);
      expect(find.text('Return to transcript'), findsOneWidget);
      await tester.tap(find.text('Return to transcript'));
      await tester.pumpAndSettle();
      expect(find.text('Live transcript'), findsOneWidget);
      expect(find.text('Transcript history'), findsNothing);
      expect(navigation.routeInformationProvider.value.uri.path, '/listen');
      expect(service.stopCalls, 0);
    },
  );

  testWidgets('banner stop saves session and hides the recording indicator', (
    tester,
  ) async {
    final service = _RecordingService();
    final navigation = router('/bible/book/John/3/16');
    addTearDown(service.stream.close);
    addTearDown(navigation.dispose);
    await mount(tester, navigation, service);
    await tester.tap(find.byTooltip('Stop and save transcript'));
    await tester.pumpAndSettle();
    expect(service.stopCalls, 1);
    expect(service.saved.single.id, 'session-one');
    expect(find.text('Return to transcript'), findsNothing);
    expect(find.text('Bible reader'), findsOneWidget);
  });
}
