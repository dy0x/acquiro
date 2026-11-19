import 'dart:async';
import 'package:acquiro/services/ai_service.dart';
import 'package:acquiro/models/ai_configuration.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:acquiro/data/definition_panel_controller.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/data/saved_verses_provider.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/copybook_cell.dart';
import 'package:acquiro/widgets/definition_panel.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AI retry preserves selection and waits for user action', (
    tester,
  ) async {
    var calls = 0;
    final retry = Completer<http.Response>();
    final service = AiService(
      client: MockClient((_) async {
        calls++;
        if (calls == 1) return http.Response('private provider error', 503);
        return retry.future;
      }),
    );
    addTearDown(service.dispose);
    final container = ProviderContainer(
      overrides: [
        aiServiceProvider.overrideWithValue(service),
        aiConfigurationProvider.overrideWithValue(
          const AiConfiguration(
            provider: AiProvider.deepSeek,
            apiKey: 'secret',
            model: 'model',
          ),
        ),
        premiumEnabledProvider.overrideWith((ref) => true),
      ],
    );
    addTearDown(container.dispose);
    final selection = ReaderSelection(
      entry: const DictionaryEntry(
        term: '神',
        reading: 'shén',
        glosses: ['God'],
      ),
      selectedText: '神',
      language: TargetLanguage.chineseCUV,
      verseContext: '起初神创造天地。',
      anchorPosition: Offset.zero,
    );
    final controller = container.read(
      definitionPanelControllerProvider.notifier,
    );
    controller.setSelectionContext(
      DefinitionSelectionContext(selections: [selection], selectedIndex: 0),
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
    controller.setSection(DefinitionPanelSection.explain);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('private provider error'), findsNothing);
    // Rebuild the parent without changing the request inputs.
    controller.setSelectionContext(
      DefinitionSelectionContext(selections: [selection], selectedIndex: 0),
    );
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tester.ensureVisible(find.text('Retry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Retry'), findsNothing);
    expect(
      container.read(definitionPanelControllerProvider).selection,
      same(selection),
    );
    expect(
      container.read(definitionPanelControllerProvider).activeSection,
      DefinitionPanelSection.explain,
    );
    retry.complete(
      http.Response(
        '{"choices":[{"message":{"content":"Meaning: God"}}]}',
        200,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('God'), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('shows meanings before context and separates readings', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(definitionPanelControllerProvider.notifier)
        .setSelectionContext(
          DefinitionSelectionContext(
            selections: [
              ReaderSelection(
                entry: DictionaryEntry(
                  term: '发',
                  reading: 'fā',
                  glosses: ['to send out', 'to develop'],
                  alternatives: [
                    DictionaryEntry(
                      term: '发',
                      reading: 'fà',
                      glosses: ['hair'],
                    ),
                  ],
                ),
                selectedText: '发',
                verseContext: '灾病发在疮中',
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
    expect(find.text('to send out'), findsOneWidget);
    expect(find.text('to develop'), findsOneWidget);
    await tester.ensureVisible(
      find.text('ANOTHER READING · fà', skipOffstage: false),
    );
    await tester.pumpAndSettle();
    expect(find.text('ANOTHER READING · fà'), findsOneWidget);
    expect(find.text('hair'), findsOneWidget);
    expect(find.textContaining('Dictionary gloss:'), findsNothing);
  });

  Future<void> openPanel(
    WidgetTester tester,
    ProviderContainer container,
    ReaderSelection selection,
  ) async {
    container
        .read(definitionPanelControllerProvider.notifier)
        .setSelectionContext(
          DefinitionSelectionContext(selections: [selection], selectedIndex: 0),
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
  }

  final chineseSelection = ReaderSelection(
    entry: const DictionaryEntry(
      term: '独生子',
      reading: 'dúshēngzǐ',
      glosses: ['only son'],
    ),
    selectedText: '独生子',
    language: TargetLanguage.chineseCUV,
    verseContext: '神爱世人，甚至将他的独生子赐给他们',
    bookAbbr: 'JHN',
    chapter: 3,
    verse: 16,
    anchorPosition: Offset.zero,
  );

  testWidgets('without AI the panel offers only offline sections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await openPanel(tester, container, chineseSelection);

    expect(find.text('Meaning'), findsOneWidget);
    expect(find.text('Characters'), findsOneWidget);
    expect(find.text('Images'), findsNothing);
    expect(find.text('AI'), findsNothing);
    expect(find.byIcon(CupertinoIcons.lock_fill), findsNothing);
    expect(find.byTooltip('Play pronunciation'), findsOneWidget);
    expect(
      find.textContaining('More → AI API', skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('AI tools share one section with their own picker', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [premiumEnabledProvider.overrideWith((ref) => true)],
    );
    addTearDown(container.dispose);
    await openPanel(tester, container, chineseSelection);

    expect(find.text('Images'), findsOneWidget);
    await tester.tap(find.text('AI'));
    await tester.pump();
    expect(
      container.read(definitionPanelControllerProvider).activeSection,
      DefinitionPanelSection.explain,
    );
    expect(find.text('Examples'), findsOneWidget);
    await tester.tap(find.text('Examples'));
    await tester.pump();
    expect(
      container.read(definitionPanelControllerProvider).activeSection,
      DefinitionPanelSection.examples,
    );
    expect(
      find.textContaining('More → AI API', skipOffstage: false),
      findsNothing,
    );
  });

  testWidgets('verse can be saved from its context in the dictionary', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await openPanel(tester, container, chineseSelection);

    final save = find.text('Save verse', skipOffstage: false);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pump();
    expect(container.read(savedVersesProvider), hasLength(1));
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('word header stays visible and the sheet still closes after '
      'scrolling the meanings', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await openPanel(tester, container, chineseSelection);

    await tester.drag(find.text('only son'), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('独').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Close definition').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.fling(
      find.byType(Scrollable).last,
      const Offset(0, 900),
      2500,
    );
    await tester.pumpAndSettle();
    // Pulling down from the top of the list may already close the sheet;
    // otherwise the header drag finishes it.
    if (find.text('独').evaluate().isNotEmpty) {
      await tester.fling(find.text('独'), const Offset(0, 600), 2500);
      await tester.pumpAndSettle();
    }
    expect(
      container.read(definitionPanelControllerProvider).isPanelOpen,
      isFalse,
    );
  });

  testWidgets('Chinese words sit in copybook squares with a frequency line', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await openPanel(
      tester,
      container,
      chineseSelection.copyWith(
        entry: const DictionaryEntry(
          term: '独生子',
          reading: 'dúshēngzǐ',
          glosses: ['only son'],
          frequencies: [
            DictionaryFrequency(source: 'CUV', rank: 558, displayValue: '558'),
            DictionaryFrequency(
              source: 'BLCU',
              rank: 4909,
              displayValue: '4909',
            ),
          ],
        ),
      ),
    );

    expect(find.byType(CopybookCell), findsNWidgets(3));
    expect(find.text('Bible #558 · Daily life #4,909'), findsOneWidget);
  });
}
