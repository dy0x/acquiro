import 'dart:async';

import 'package:acquiro/data/definition_panel_controller.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/image_search_result.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:acquiro/services/ai_service.dart';
import 'package:acquiro/services/image_search_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/definition_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class Planner extends AiService {
  final result = Completer<String?>();
  @override
  Future<String?> planImageQuery({required ReaderSelection selection}) =>
      result.future;
  @override
  void cancelAppleRequests() {}
  @override
  void cancelImagePlanning() {}
}

class Images implements ImageSearchService {
  final calls = <({String? query, String? planned})>[];
  bool fail = false;
  @override
  Future<List<ImageSearchResult>> search({
    required ReaderSelection selection,
    String? query,
    String? plannedQuery,
  }) async {
    calls.add((query: query, planned: plannedQuery));
    if (fail) throw Exception('retrieval failed');
    return [];
  }
}

Future<void> open(
  WidgetTester tester,
  Planner planner,
  Images images, {
  String gloss = 'head',
  bool alternativeReading = false,
}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final container = ProviderContainer(
    overrides: [
      premiumEnabledProvider.overrideWith((ref) => true),
      aiServiceProvider.overrideWithValue(planner),
      definitionImageSearchProvider.overrideWithValue(images),
    ],
  );
  addTearDown(container.dispose);
  container
      .read(definitionPanelControllerProvider.notifier)
      .setSelectionContext(
        DefinitionSelectionContext(
          selections: [
            ReaderSelection(
              entry: DictionaryEntry(
                term: '头',
                reading: 'tóu',
                glosses: [gloss],
                alternatives: alternativeReading
                    ? [
                        const DictionaryEntry(
                          term: '头',
                          reading: 'tou',
                          glosses: ['suffix for nouns'],
                        ),
                      ]
                    : const [],
              ),
              selectedText: '头',
              verseContext: '头',
              language: TargetLanguage.chineseCUV,
              anchorPosition: Offset.zero,
            ),
          ],
          selectedIndex: 0,
        ),
      );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(AppThemeMode.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDefinitionPanel(context),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  container
      .read(definitionPanelControllerProvider.notifier)
      .setSection(DefinitionPanelSection.images);
  await tester.pump();
}

void main() {
  testWidgets(
    'technical failure falls back to a cleaned strict dictionary query',
    (tester) async {
      final planner = Planner();
      final images = Images();
      await open(tester, planner, images, gloss: 'the head');
      planner.result.completeError(Exception('unavailable'));
      await tester.pumpAndSettle();
      expect(images.calls.single, (query: 'head', planned: null));
    },
  );
  testWidgets('head falls back even when it has another reading', (
    tester,
  ) async {
    final planner = Planner();
    final images = Images();
    await open(tester, planner, images, alternativeReading: true);
    planner.result.completeError(Exception('unavailable'));
    await tester.pumpAndSettle();
    expect(images.calls.single, (query: 'head', planned: null));
  });
  testWidgets('classifier metadata does not block fallback', (tester) async {
    final planner = Planner();
    final images = Images();
    await open(tester, planner, images, gloss: 'light; ray (CL:道[dào])');
    planner.result.completeError(Exception('unavailable'));
    await tester.pumpAndSettle();
    expect(images.calls.single, (query: 'light', planned: null));
  });
  testWidgets('intentional null abstains', (tester) async {
    final planner = Planner();
    final images = Images();
    await open(tester, planner, images);
    planner.result.complete(null);
    await tester.pumpAndSettle();
    expect(images.calls, isEmpty);
  });
  testWidgets('timeout falls back and ignores a late plan', (tester) async {
    final planner = Planner();
    final images = Images();
    await open(tester, planner, images);
    await tester.pump(const Duration(seconds: 13));
    await tester.pumpAndSettle();
    planner.result.complete('late plan');
    await tester.pumpAndSettle();
    expect(images.calls, [(query: 'head', planned: null)]);
  });
  testWidgets(
    'editing during planning prevents fallback even after reverting',
    (tester) async {
      final planner = Planner();
      final images = Images();
      await open(tester, planner, images);
      await tester.enterText(find.byType(TextField), 'edited');
      await tester.enterText(find.byType(TextField), 'head');
      planner.result.completeError(Exception('unavailable'));
      await tester.pumpAndSettle();
      expect(images.calls, isEmpty);
      expect(find.text('head'), findsOneWidget);
    },
  );
  testWidgets('qualified senses abstain on failure', (tester) async {
    final planner = Planner();
    final images = Images();
    await open(tester, planner, images, gloss: '(Christianity) God');
    planner.result.completeError(Exception('unavailable'));
    await tester.pumpAndSettle();
    expect(images.calls, isEmpty);
  });
  testWidgets('retrieval retry retains the planned query mode', (tester) async {
    final planner = Planner();
    final images = Images()..fail = true;
    await open(tester, planner, images);
    planner.result.complete('human head');
    await tester.pumpAndSettle();
    images.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(images.calls, [
      (query: null, planned: 'human head'),
      (query: null, planned: 'human head'),
    ]);
  });
}
