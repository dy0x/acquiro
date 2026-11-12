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
