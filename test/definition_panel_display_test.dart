import 'dart:async';
import 'package:acquiro/services/ai_service.dart';
import 'package:acquiro/models/ai_configuration.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:acquiro/data/definition_panel_controller.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/definition_panel.dart';
import 'package:flutter/material.dart';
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
    expect(find.text('Dictionary meanings'), findsOneWidget);
    expect(find.text('to develop'), findsOneWidget);
    await tester.drag(find.text('to develop'), const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(find.text('Another reading · fà'), findsOneWidget);
    expect(find.text('hair'), findsOneWidget);
    expect(find.textContaining('Dictionary gloss:'), findsNothing);
  });
}
