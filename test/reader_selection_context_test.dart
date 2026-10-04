import 'package:acquiro/data/definition_panel_controller.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:acquiro/models/verse.dart';
import 'package:acquiro/services/reader_selection_context.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('arrows cross verses, skip unknown text, and retain verse offsets', () {
    const first = DictionaryEntry(term: '神', reading: 'shen', glosses: ['God']);
    const next = DictionaryEntry(term: '地', reading: 'di', glosses: ['earth']);
    final verses = [
      for (final (number, text) in [(1, '神。'), (2, '？'), (3, ' 地！')])
        Verse(
          bookAbbr: 'Gen',
          chapter: 1,
          verse: number,
          rawText: text,
          text: text,
        ),
    ];
    final segments = <int, List<Segment>>{
      1: [
        const Segment(text: '神', entry: first),
        const Segment(text: '。', isPunctuation: true),
      ],
      2: [const Segment(text: '？', isPunctuation: true)],
      3: [
        const Segment(text: ' '),
        const Segment(text: '地', entry: next),
        const Segment(text: '！', isPunctuation: true),
      ],
    };
    final selected = ReaderSelection(
      entry: first,
      selectedText: '神',
      verseContext: verses.first.text,
      bookAbbr: 'Gen',
      chapter: 1,
      verse: 1,
      language: TargetLanguage.chineseCUV,
      anchorPosition: Offset.zero,
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(
      definitionPanelControllerProvider.notifier,
    );
    controller.setSelectionContext(
      buildChapterSelectionContext(
        verses: verses,
        getSegments: (verse) => segments[verse.verse]!,
        selected: selected,
      ),
    );
    expect(
      container.read(definitionPanelControllerProvider).canSelectPrevious,
      isFalse,
    );
    expect(
      container.read(definitionPanelControllerProvider).canSelectNext,
      isTrue,
    );
    controller.selectNext();
    final destination = container
        .read(definitionPanelControllerProvider)
        .selection!;
    expect(destination.verse, 3);
    expect(destination.selectedText, '地');
    expect(destination.verseContext, ' 地！');
    expect(destination.tokenIndex, 1);
    expect(destination.verseContextSelectionStart, 1);
    expect(destination.verseContextSelectionEnd, 2);
    expect(
      container.read(definitionPanelControllerProvider).canSelectNext,
      isFalse,
    );
    controller.selectPrevious();
    expect(
      container.read(definitionPanelControllerProvider).selection!.verse,
      1,
    );
    final reopened = buildChapterSelectionContext(
      verses: verses,
      getSegments: (verse) => segments[verse.verse]!,
      selected: destination,
    );
    expect(reopened.selectedIndex, 1);
    expect(reopened.canSelectPrevious, isTrue);
  });
}
