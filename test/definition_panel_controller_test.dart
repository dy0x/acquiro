import 'package:acquiro/data/definition_panel_controller.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ReaderSelection selection(String term, int verse) {
    return ReaderSelection(
      entry: DictionaryEntry(term: term, reading: '', glosses: [term]),
      selectedText: term,
      verseContext: 'verse context',
      bookAbbr: 'Gen',
      chapter: 1,
      verse: verse,
      language: TargetLanguage.chineseCUV,
      anchorPosition: Offset.zero,
    );
  }

  test('controller moves through previous and next selections', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final controller = container.read(
      definitionPanelControllerProvider.notifier,
    );
    controller.setSelectionContext(
      DefinitionSelectionContext(
        selections: [selection('起初', 1), selection('神', 1), selection('创造', 1)],
        selectedIndex: 1,
      ),
    );

    expect(
      container.read(definitionPanelControllerProvider).selection?.selectedText,
      '神',
    );
    expect(
      container.read(definitionPanelControllerProvider).canSelectPrevious,
      isTrue,
    );
    expect(
      container.read(definitionPanelControllerProvider).canSelectNext,
      isTrue,
    );

    controller.selectNext();
    expect(
      container.read(definitionPanelControllerProvider).selection?.selectedText,
      '创造',
    );
    expect(
      container.read(definitionPanelControllerProvider).canSelectNext,
      isFalse,
    );

    controller.selectPrevious();
    expect(
      container.read(definitionPanelControllerProvider).selection?.selectedText,
      '神',
    );
  });
}
