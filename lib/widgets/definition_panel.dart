import '../services/labeled_ai_sections.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/definition_panel_controller.dart';
import '../data/preferences.dart';
import '../data/saved_verses_provider.dart';
import '../models/image_search_result.dart';
import '../models/ai_configuration.dart';
import '../models/reader_selection.dart';
import '../models/language.dart';
import '../models/saved_verse.dart';
import '../services/ai_service.dart';
import '../services/sentence_breakdown.dart';
import '../services/example_sentences.dart';
import '../services/external_dictionary_links.dart';
import '../services/image_search_service.dart';
import '../theme/app_theme.dart';
import 'copybook_cell.dart';
import 'word_frequency_view.dart' show frequencyLine;
import '../services/chinese_tones.dart';
import 'word_audio_view.dart';
import '../services/word_audio_service.dart';
import 'character_components_view.dart';
import '../theme/reader_fonts.dart';

final definitionImageSearchProvider = Provider<ImageSearchService>(
  (ref) => imageSearchService,
);

Future<void> showDefinitionPanel(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final controller = container.read(definitionPanelControllerProvider.notifier);
  controller.openPanel();
  final ai = container.read(aiServiceProvider);
  final subscription = container.listen(definitionPanelControllerProvider, (
    previous,
    next,
  ) {
    if (previous?.selection != next.selection ||
        previous?.activeSection != next.activeSection) {
      ai.cancelAppleRequests();
    }
  });

  try {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _DefinitionPanelSheet(),
    );
  } finally {
    subscription.close();
    ai.cancelAppleRequests();
    controller.closePanel();
  }
}

class _DefinitionPanelSheet extends ConsumerStatefulWidget {
  const _DefinitionPanelSheet();

  @override
  ConsumerState<_DefinitionPanelSheet> createState() =>
      _DefinitionPanelSheetState();
}

class _DefinitionPanelSheetState extends ConsumerState<_DefinitionPanelSheet> {
  static const _minSize = 0.42;
  static const _midSize = 0.58;
  static const _maxSize = 0.92;
  final _sheet = DraggableScrollableController();

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  /// The header stays put while the sections scroll, so dragging it is how
  /// the sheet resizes or closes from the top.
  void _dragHeader(DragUpdateDetails details) {
    if (!_sheet.isAttached) return;
    final size = _sheet.size - _sheet.pixelsToSize(details.primaryDelta ?? 0);
    _sheet.jumpTo(size.clamp(_minSize, _maxSize));
  }

  void _settleHeader(DragEndDetails details) {
    if (!_sheet.isAttached) return;
    final velocity = details.primaryVelocity ?? 0;
    final size = _sheet.size;
    if (velocity > 700 && size <= _midSize + 0.01) {
      Navigator.of(context).maybePop();
      return;
    }
    final target = velocity < -700
        ? _maxSize
        : velocity > 700
        ? _midSize
        : (size - _midSize).abs() < (size - _maxSize).abs()
        ? _midSize
        : _maxSize;
    _sheet.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final state = ref.watch(definitionPanelControllerProvider);
    final controller = ref.read(definitionPanelControllerProvider.notifier);
    final selection = state.selection;
    if (selection == null) return const SizedBox.shrink();
    final sections = _visibleSections(ref, selection);
    final frequency = frequencyLine(selection.frequencies);

    return DraggableScrollableSheet(
      controller: _sheet,
      expand: false,
      initialChildSize: _midSize,
      minChildSize: _minSize,
      maxChildSize: _maxSize,
      snap: true,
      snapSizes: const [_midSize, _maxSize],
      builder: (context, scrollController) => Material(
        color: colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: _dragHeader,
              onVerticalDragEnd: _settleHeader,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                    child: Column(
                      children: [
                        Center(
                          child: Container(
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color: colors.border,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: _WordGlyphs(
                                    selection: selection,
                                    colors: colors,
                                  ),
                                ),
                              ),
                            ),
                            _PanelNavButton(
                              label: 'Previous word',
                              icon: CupertinoIcons.chevron_back,
                              enabled: state.canSelectPrevious,
                              colors: colors,
                              onTap: controller.selectPrevious,
                            ),
                            _PanelNavButton(
                              label: 'Next word',
                              icon: CupertinoIcons.chevron_forward,
                              enabled: state.canSelectNext,
                              colors: colors,
                              onTap: controller.selectNext,
                            ),
                            const SizedBox(width: 10),
                            IconButton(
                              tooltip: 'Close definition',
                              onPressed: () => Navigator.of(context).pop(),
                              icon: Icon(
                                CupertinoIcons.xmark,
                                color: colors.muted,
                              ),
                            ),
                          ],
                        ),
                        // The reading gets its own line so long pinyin
                        // never wraps beside the characters. Frequency sits
                        // at the right of that line, under the controls,
                        // and drops beneath the reading when both won't fit.
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              children: [
                                _WordReading(
                                  selection: selection,
                                  colors: colors,
                                ),
                                if (frequency.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: Text(
                                      frequency,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colors.muted,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: colors.divider),
                  if (sections.length > 1) ...[
                    SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final section in sections)
                            _SectionChip(section: section),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: colors.divider),
                  ],
                ],
              ),
            ),
            Expanded(
              // Each section's own vertical list scrolls with the sheet, so
              // pulling down at the top of a list shrinks or closes it.
              child: PrimaryScrollController(
                controller: scrollController,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: _PanelContent(selection: selection),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _aiSections = {
  DefinitionPanelSection.explain,
  DefinitionPanelSection.examples,
  DefinitionPanelSection.breakdown,
  DefinitionPanelSection.translate,
};

/// Top-level sections for the current word. The AI tools share one entry,
/// pronunciation lives in the header and external links sit under the
/// dictionary meanings, so the strip never shows more than four choices.
List<DefinitionPanelSection> _visibleSections(
  WidgetRef ref,
  ReaderSelection selection,
) {
  final aiEnabled = ref.watch(premiumEnabledProvider);
  return [
    DefinitionPanelSection.dictionary,
    if (selection.language == TargetLanguage.chineseCUV)
      DefinitionPanelSection.components,
    if (aiEnabled) DefinitionPanelSection.images,
    if (aiEnabled) DefinitionPanelSection.explain,
  ];
}

/// The selected word. Chinese characters sit in copybook (田字格) squares;
/// other scripts are set as plain text.
class _WordGlyphs extends StatelessWidget {
  final ReaderSelection selection;
  final AppColors colors;

  const _WordGlyphs({required this.selection, required this.colors});

  @override
  Widget build(BuildContext context) {
    final characters = selection.selectedText.runes
        .map(String.fromCharCode)
        .toList();
    final copybook =
        selection.language == TargetLanguage.chineseCUV &&
        characters.isNotEmpty &&
        characters.length <= 4;
    if (!copybook) {
      return Text(
        selection.selectedText,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: colors.text,
        ),
      );
    }
    final size = MediaQuery.textScalerOf(context).scale(40).clamp(40, 64);
    return Semantics(
      label: selection.selectedText,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, character) in characters.indexed) ...[
            if (index > 0) const SizedBox(width: 4),
            CopybookCell(
              character: character,
              size: size.toDouble(),
              colors: colors,
            ),
          ],
        ],
      ),
    );
  }
}

/// Pinyin (tone-coloured when tone colouring is on) and pronunciation.
class _WordReading extends ConsumerWidget {
  final ReaderSelection selection;
  final AppColors colors;

  const _WordReading({required this.selection, required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chinese = selection.language == TargetLanguage.chineseCUV;
    final reading = selection.reading;
    final style = TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w500,
      color: colors.text,
    );
    final count = selection.selectedText.runes.length;
    final syllables = chinese && ref.watch(toneColoringProvider)
        ? ChineseTones.syllablesForReading(reading, count)
        : null;
    final tones = syllables == null
        ? null
        : ChineseTones.forReading(reading, count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (reading.isNotEmpty)
              Flexible(
                child: Text.rich(
                  syllables == null || tones == null
                      ? TextSpan(text: reading)
                      : TextSpan(
                          children: [
                            for (final (i, syllable) in syllables.indexed)
                              TextSpan(
                                text: syllable,
                                style: TextStyle(
                                  color: colors.toneColor(tones[i]),
                                ),
                              ),
                          ],
                        ),
                  style: style,
                ),
              ),
            if (chinese)
              _PronounceButton(word: selection.selectedText, colors: colors),
          ],
        ),
      ],
    );
  }
}

class _PanelNavButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool enabled;
  final AppColors colors;
  final VoidCallback onTap;

  const _PanelNavButton({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label,
      onPressed: enabled ? onTap : null,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      padding: EdgeInsets.zero,
      icon: Icon(
        icon,
        size: 18,
        color: enabled ? colors.text : colors.verseNumber,
      ),
    );
  }
}

class _PronounceButton extends ConsumerStatefulWidget {
  final String word;
  final AppColors colors;

  const _PronounceButton({required this.word, required this.colors});

  @override
  ConsumerState<_PronounceButton> createState() => _PronounceButtonState();
}

class _PronounceButtonState extends ConsumerState<_PronounceButton> {
  final _service = WordAudioService();
  bool _playing = false;

  Future<void> _play() async {
    setState(() => _playing = true);
    try {
      await _service.speak(widget.word);
    } catch (_) {
      // The audio section explains voice problems and links to Settings.
      if (mounted) {
        ref
            .read(definitionPanelControllerProvider.notifier)
            .setSection(DefinitionPanelSection.audio);
      }
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Play pronunciation',
      onPressed: _playing ? null : _play,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: Icon(
        _playing ? CupertinoIcons.waveform : CupertinoIcons.speaker_2,
        size: 20,
        color: widget.colors.muted,
      ),
      disabledColor: widget.colors.muted,
    );
  }
}

class _SectionChip extends ConsumerWidget {
  final DefinitionPanelSection section;

  const _SectionChip({required this.section});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final active = ref.watch(
      definitionPanelControllerProvider.select((state) => state.activeSection),
    );
    final isAi = section == DefinitionPanelSection.explain;
    final selected = isAi ? _aiSections.contains(active) : active == section;
    final label = switch (section) {
      DefinitionPanelSection.dictionary => 'Meaning',
      DefinitionPanelSection.components => 'Characters',
      DefinitionPanelSection.images => 'Images',
      DefinitionPanelSection.explain => 'AI',
      _ => '',
    };

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selected,
        label: isAi ? 'AI tools' : label,
        excludeSemantics: true,
        child: Material(
          color: selected ? colors.accentWash : Colors.transparent,
          shape: StadiumBorder(
            side: BorderSide(
              color: selected ? colors.accentLine : colors.border,
            ),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () {
              if (selected) return;
              ref
                  .read(definitionPanelControllerProvider.notifier)
                  .setSection(section);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: selected ? colors.accent : colors.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelContent extends ConsumerWidget {
  final ReaderSelection selection;

  const _PanelContent({required this.selection});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(definitionPanelControllerProvider).activeSection;
    final premiumEnabled = ref.watch(premiumEnabledProvider);
    final gated = !_isSectionFree(section) && !premiumEnabled;
    if (gated) {
      return _LockedView(
        title: _titleForSection(section),
        message:
            'Enable AI Powered features in More → AI API to use this tool.',
      );
    }

    final content = switch (section) {
      DefinitionPanelSection.components => CharacterComponentsView(
        text: selection.selectedText,
        wordGlosses: selection.dictionaryGlosses,
      ),
      DefinitionPanelSection.dictionary => _DictionaryContent(
        selection: selection,
      ),
      DefinitionPanelSection.audio => WordAudioView(
        word: selection.selectedText,
        supported: selection.language == TargetLanguage.chineseCUV,
      ),
      DefinitionPanelSection.images => _ImagesContent(selection: selection),
      DefinitionPanelSection.examples => _AiContent(
        title: 'Example sentences · AI',
        selectedWord: selection.selectedText,
        task: AiTask.examples,
        configuration: ref.watch(aiConfigurationProvider),
        selection: selection,
        nativeLanguage: ref.watch(nativeLanguageProvider),
      ),
      DefinitionPanelSection.explain => _AiContent(
        title: 'Explain in context',
        task: AiTask.explain,
        configuration: ref.watch(aiConfigurationProvider),
        selection: selection,
        nativeLanguage: ref.watch(nativeLanguageProvider),
      ),
      DefinitionPanelSection.breakdown => _AiContent(
        title: 'Sentence breakdown',
        task: AiTask.breakdown,
        configuration: ref.watch(aiConfigurationProvider),
        selection: selection,
        nativeLanguage: ref.watch(nativeLanguageProvider),
      ),
      DefinitionPanelSection.translate => _AiContent(
        title: 'Translate',
        task: AiTask.translate,
        configuration: ref.watch(aiConfigurationProvider),
        selection: selection,
        nativeLanguage: ref.watch(nativeLanguageProvider),
      ),
      DefinitionPanelSection.links => _LinksContent(selection: selection),
    };
    if (!_aiSections.contains(section)) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AiToolPicker(active: section),
        const SizedBox(height: 16),
        Expanded(child: content),
      ],
    );
  }

  bool _isSectionFree(DefinitionPanelSection section) {
    // Pronunciation uses the on-device voice, so it needs no AI provider.
    return section == DefinitionPanelSection.audio ||
        section == DefinitionPanelSection.components ||
        section == DefinitionPanelSection.dictionary ||
        section == DefinitionPanelSection.links;
  }

  String _titleForSection(DefinitionPanelSection section) {
    return switch (section) {
      DefinitionPanelSection.dictionary => 'Dictionary',
      DefinitionPanelSection.components => 'Components',
      DefinitionPanelSection.audio => 'Word audio',
      DefinitionPanelSection.images => 'Images',
      DefinitionPanelSection.examples => 'Example sentences',
      DefinitionPanelSection.explain => 'Explain in context',
      DefinitionPanelSection.breakdown => 'Sentence breakdown',
      DefinitionPanelSection.translate => 'Translate',
      DefinitionPanelSection.links => 'Links',
    };
  }
}

class _AiToolPicker extends ConsumerWidget {
  final DefinitionPanelSection active;

  const _AiToolPicker({required this.active});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    const labels = {
      DefinitionPanelSection.explain: 'Explain',
      DefinitionPanelSection.examples: 'Examples',
      DefinitionPanelSection.breakdown: 'Sentence',
      DefinitionPanelSection.translate: 'Translate',
    };
    return CupertinoSlidingSegmentedControl<DefinitionPanelSection>(
      groupValue: active,
      backgroundColor: colors.divider,
      thumbColor: colors.background,
      children: {
        for (final entry in labels.entries)
          entry.key: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              entry.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: entry.key == active
                    ? FontWeight.w600
                    : FontWeight.w500,
                color: colors.text,
              ),
            ),
          ),
      },
      onValueChanged: (section) {
        if (section == null) return;
        ref
            .read(definitionPanelControllerProvider.notifier)
            .setSection(section);
      },
    );
  }
}

class _VerseContextText extends StatelessWidget {
  final ReaderSelection selection;
  final AppColors colors;

  const _VerseContextText({required this.selection, required this.colors});

  @override
  Widget build(BuildContext context) {
    final contextText = selection.verseContext ?? '';
    final baseStyle = TextStyle(fontSize: 16, height: 1.6, color: colors.text);
    final selectedStyle = baseStyle.copyWith(
      backgroundColor: colors.accentWash,
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.underline,
      decorationColor: colors.accent,
      decorationThickness: 2,
    );
    var start = selection.verseContextSelectionStart;
    var end = selection.verseContextSelectionEnd;

    if (start == null ||
        end == null ||
        start < 0 ||
        end > contextText.length ||
        start >= end) {
      final fallbackStart = contextText.indexOf(selection.selectedText);
      if (fallbackStart >= 0) {
        start = fallbackStart;
        end = fallbackStart + selection.selectedText.length;
      }
    }

    if (start == null ||
        end == null ||
        start < 0 ||
        end > contextText.length ||
        start >= end) {
      return Text(contextText, style: baseStyle);
    }

    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          TextSpan(text: contextText.substring(0, start)),
          TextSpan(
            text: contextText.substring(start, end),
            style: selectedStyle,
          ),
          TextSpan(text: contextText.substring(end)),
        ],
      ),
    );
  }
}

class _DictionaryContent extends ConsumerWidget {
  final ReaderSelection selection;

  const _DictionaryContent({required this.selection});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final savedVerse = selection.hasBibleReference
        ? SavedVerse(
            bookAbbr: selection.bookAbbr,
            chapter: selection.chapter,
            verse: selection.verse,
            text: selection.verseContext ?? '',
          )
        : null;
    final isSaved =
        savedVerse != null &&
        ref.watch(savedVersesProvider).contains(savedVerse);
    final links = buildExternalDictionaryLinks(selection);
    final aiEnabled = ref.watch(premiumEnabledProvider);
    Widget senses(List<String> glosses) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, gloss) in glosses.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 26,
                  child: Text(
                    '${index + 1}.',
                    style: TextStyle(fontSize: 14, color: colors.muted),
                  ),
                ),
                Expanded(
                  child: Text(
                    gloss,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.5,
                      color: colors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    // Same label style as Settings sections. A reading keeps its case.
    Widget heading(String title, {String? detail}) => Text(
      [title.toUpperCase(), ?detail].join(' · '),
      style: TextStyle(
        fontSize: 12,
        letterSpacing: 0.8,
        fontWeight: FontWeight.w600,
        color: colors.muted,
      ),
    );

    return ListView(
      children: [
        if (selection.glosses.isEmpty)
          Text(
            'No dictionary meanings available',
            style: TextStyle(color: colors.muted),
          )
        else
          senses(selection.glosses),
        for (final alternative in selection.entry.alternatives) ...[
          const SizedBox(height: 12),
          alternative.reading.isEmpty ||
                  alternative.reading == selection.reading
              ? heading('Another dictionary entry')
              : heading('Another reading', detail: alternative.reading),
          const SizedBox(height: 8),
          senses(alternative.glosses),
        ],
        if (selection.verseContext != null &&
            selection.verseContext!.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: heading(
                  selection.isTranscript
                      ? 'Transcript context'
                      : 'Verse context',
                ),
              ),
              if (savedVerse != null)
                TextButton.icon(
                  onPressed: () =>
                      ref.read(savedVersesProvider.notifier).toggle(savedVerse),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.text,
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: Icon(
                    isSaved
                        ? CupertinoIcons.bookmark_fill
                        : CupertinoIcons.bookmark,
                    size: 18,
                  ),
                  label: Text(
                    isSaved ? 'Saved' : 'Save verse',
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          _VerseContextText(selection: selection, colors: colors),
        ],
        if (links.isNotEmpty) ...[
          const SizedBox(height: 24),
          heading('External sources'),
          const SizedBox(height: 4),
          _LinksContent(selection: selection, embedded: true),
        ],
        if (!aiEnabled) ...[
          const SizedBox(height: 20),
          Text(
            'Explanations, example sentences and translations are '
            'available after you add an AI provider in More → AI API.',
            style: TextStyle(fontSize: 13, height: 1.45, color: colors.muted),
          ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }
}

class _ImagesContent extends ConsumerStatefulWidget {
  final ReaderSelection selection;

  const _ImagesContent({required this.selection});

  @override
  ConsumerState<_ImagesContent> createState() => _ImagesContentState();
}

class _ImagesContentState extends ConsumerState<_ImagesContent> {
  late Future<List<ImageSearchResult>> _future;
  late String _query;
  int _requestVersion = 0;
  bool _planningUnavailable = false;
  String? _retrievalQuery;
  bool _retrievalPlanned = false;

  @override
  void initState() {
    super.initState();
    _query =
        imageSearchService.buildQueries(widget.selection).firstOrNull ?? '';
    _future = _searchWithPlanning(widget.selection, ++_requestVersion);
  }

  Future<List<ImageSearchResult>> _searchWithPlanning(
    ReaderSelection selection,
    int version,
  ) async {
    String? plannedQuery;
    var planningFailed = false;
    try {
      plannedQuery = await ref
          .read(aiServiceProvider)
          .planImageQuery(selection: selection)
          .timeout(const Duration(seconds: 12));
    } catch (_) {
      if (mounted && version == _requestVersion) {
        ref.read(aiServiceProvider).cancelImagePlanning();
      }
      planningFailed = true;
    }
    if (!mounted || version != _requestVersion) return const [];
    if (plannedQuery != null) {
      _query = plannedQuery;
      return _retrieve(selection, plannedQuery, planned: true);
    }
    if (planningFailed) {
      // Cleaning drops dictionary qualifiers. Do not silently broaden a
      // qualified sense or proper name when the contextual planner is down.
      final gloss = (selection.glosses.firstOrNull ?? '')
          .replaceAll(RegExp(r'\(CL:[^)]*\)', caseSensitive: false), '')
          .trim();
      final fallback = imageSearchService.buildQueries(selection).firstOrNull;
      if (gloss.isNotEmpty &&
          !RegExp(r'[A-Z()]').hasMatch(gloss) &&
          fallback != null &&
          fallback.isNotEmpty) {
        _query = fallback;
        return _retrieve(selection, fallback, planned: false);
      }
    }
    _planningUnavailable = true;
    return const [];
  }

  Future<List<ImageSearchResult>> _retrieve(
    ReaderSelection selection,
    String query, {
    required bool planned,
  }) {
    _retrievalQuery = query;
    _retrievalPlanned = planned;
    return ref
        .read(definitionImageSearchProvider)
        .search(
          selection: selection,
          query: planned ? null : query,
          plannedQuery: planned ? query : null,
        );
  }

  @override
  void didUpdateWidget(covariant _ImagesContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selection.cacheKey != widget.selection.cacheKey) {
      _query =
          imageSearchService.buildQueries(widget.selection).firstOrNull ?? '';
      _planningUnavailable = false;
      _future = _searchWithPlanning(widget.selection, ++_requestVersion);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      children: [
        Expanded(
          child: FutureBuilder<List<ImageSearchResult>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.muted,
                  ),
                );
              }
              if (snapshot.hasError) {
                return _ErrorView(
                  message: snapshot.error.toString().replaceFirst(
                    'Exception: ',
                    '',
                  ),
                  onRetry: () {
                    setState(() {
                      _future = _retrieve(
                        widget.selection,
                        _retrievalQuery ?? _query,
                        planned: _retrievalPlanned,
                      );
                    });
                  },
                );
              }
              final results = snapshot.data ?? const <ImageSearchResult>[];
              if (results.isEmpty) {
                return _ComingSoonView(
                  title: 'No pictures for this word',
                  message: _planningUnavailable
                      ? 'This meaning is hard to show in a picture.'
                      : 'The image search found nothing for “$_query”.',
                );
              }

              return GridView.builder(
                itemCount: results.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.0,
                ),
                itemBuilder: (context, index) {
                  final result = results[index];
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _showImageViewer(context, result),
                    child: Ink(
                      decoration: BoxDecoration(
                        color: colors.background,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.border),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.network(
                                result.thumbnailUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    Center(
                                      child: Icon(
                                        CupertinoIcons.photo,
                                        color: colors.muted,
                                      ),
                                    ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 10,
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withAlpha(140),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                result.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _showImageViewer(BuildContext context, ImageSearchResult result) {
    final colors = AppColors.of(context);
    showDialog(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: colors.surface,
        insetPadding: const EdgeInsets.all(20),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      result.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close image',
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: Icon(CupertinoIcons.xmark, color: colors.muted),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(result.sourceUrl),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(CupertinoIcons.arrow_up_right_square),
                label: const Text('View source'),
              ),
              Flexible(
                child: InteractiveViewer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      result.imageUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => Padding(
                        padding: const EdgeInsets.all(24),
                        child: Icon(CupertinoIcons.photo, color: colors.muted),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiContent extends ConsumerStatefulWidget {
  final String title;
  final AiTask task;
  final AiConfiguration configuration;
  final ReaderSelection selection;
  final NativeLanguage nativeLanguage;
  final String? selectedWord;

  const _AiContent({
    required this.title,
    required this.task,
    required this.configuration,
    required this.selection,
    required this.nativeLanguage,
    this.selectedWord,
  });

  @override
  ConsumerState<_AiContent> createState() => _AiContentState();
}

class _AiContentState extends ConsumerState<_AiContent> {
  late Future<String> _future;

  @override
  void initState() {
    super.initState();
    _request();
  }

  @override
  void didUpdateWidget(covariant _AiContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.task != widget.task ||
        oldWidget.selection != widget.selection ||
        oldWidget.configuration != widget.configuration ||
        oldWidget.nativeLanguage != widget.nativeLanguage) {
      _request();
    }
  }

  void _request() {
    _future = ref
        .read(aiServiceProvider)
        .run(
          configuration: widget.configuration,
          selection: widget.selection,
          nativeLanguage: widget.nativeLanguage,
          task: widget.task,
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return FutureBuilder<String>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Center(
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.muted,
            ),
          );
        }
        if (snapshot.hasError) {
          return SingleChildScrollView(
            child: _ErrorView(
              message: AiService.errorMessage(snapshot.error!),
              onRetry: () => setState(_request),
            ),
          );
        }
        return _StructuredAiView(
          title: widget.title,
          task: widget.task,
          text: snapshot.data ?? '',
          selectedWord: widget.selectedWord,
        );
      },
    );
  }
}

class _StructuredAiView extends ConsumerWidget {
  final String title;
  final AiTask task;
  final String text;
  final String? selectedWord;

  const _StructuredAiView({
    required this.title,
    required this.task,
    required this.text,
    this.selectedWord,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    return ListView(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            letterSpacing: 0.3,
            fontWeight: FontWeight.w700,
            color: colors.muted,
          ),
        ),
        const SizedBox(height: 12),
        ...switch (task) {
          AiTask.examples => _buildExamples(
            context,
            text,
            readerFontFamily(
              ref.watch(targetLanguageProvider),
              ref.watch(fontStyleProvider),
            ),
          ),
          AiTask.explain => _buildExplain(context, text),
          AiTask.breakdown => _buildBreakdown(context, text),
          AiTask.translate => _buildTranslate(context, text),
        },
      ],
    );
  }

  List<Widget> _buildExamples(
    BuildContext context,
    String text,
    String fontFamily,
  ) {
    final colors = AppColors.of(context);
    final examples = parseExampleSentences(text, selectedWord: selectedWord);
    if (examples.isEmpty) {
      return [
        Text(
          'Could not generate example sentences. Switch tabs and return to try again.',
          style: TextStyle(color: colors.muted),
        ),
      ];
    }
    return [
      for (final example in examples)
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                example.source,
                style: TextStyle(
                  color: colors.text,
                  fontFamily: fontFamily,
                  fontSize: 18,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                example.english,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Divider(height: 1, color: colors.divider),
            ],
          ),
        ),
    ];
  }

  List<Widget> _buildExplain(BuildContext context, String text) {
    final sections = parseLabeledAiSections(text, const [
      'Meaning',
      'Grammar',
      'Context',
    ]);
    if (sections.isEmpty) return [_PlainAiText(text: text)];
    return sections.entries
        .map((entry) => _SectionCard(title: entry.key, body: entry.value))
        .toList();
  }

  List<Widget> _buildTranslate(BuildContext context, String text) {
    final sections = parseLabeledAiSections(text, const [
      'Word',
      'Verse',
      'Note',
    ]);
    if (sections.isEmpty) return [_PlainAiText(text: text)];
    return sections.entries
        .map((entry) => _SectionCard(title: entry.key, body: entry.value))
        .toList();
  }

  List<Widget> _buildBreakdown(BuildContext context, String text) {
    final items = parseSentenceBreakdown(text);
    if (items.isEmpty) return [_PlainAiText(text: text)];
    return items
        .map(
          (item) => _BreakdownCard(
            segment: item.segment,
            meaning: item.meaning,
            explanation: item.explanation,
          ),
        )
        .toList();
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String body;

  const _SectionCard({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
              color: colors.muted,
            ),
          ),
          const SizedBox(height: 6),
          _InlineMarkdownText(
            body,
            style: TextStyle(fontSize: 16, height: 1.5, color: colors.text),
          ),
        ],
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  final String segment;
  final String meaning;
  final String explanation;

  const _BreakdownCard({
    required this.segment,
    required this.meaning,
    required this.explanation,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            segment,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w600,
              height: 1.4,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 6),
          _InlineMarkdownText(
            meaning,
            style: TextStyle(fontSize: 16, height: 1.5, color: colors.text),
          ),
          if (explanation.isNotEmpty) ...[
            const SizedBox(height: 4),
            _InlineMarkdownText(
              explanation,
              style: TextStyle(fontSize: 14, height: 1.5, color: colors.muted),
            ),
          ],
          const SizedBox(height: 16),
          Divider(height: 1, color: colors.divider),
        ],
      ),
    );
  }
}

class _PlainAiText extends StatelessWidget {
  final String text;

  const _PlainAiText({required this.text});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _InlineMarkdownText(
      text,
      style: TextStyle(fontSize: 16, height: 1.6, color: colors.text),
    );
  }
}

class _InlineMarkdownText extends StatelessWidget {
  final String text;
  final TextStyle style;

  const _InlineMarkdownText(this.text, {required this.style});

  @override
  Widget build(BuildContext context) {
    return Text.rich(TextSpan(style: style, children: _parseInline(text)));
  }

  List<InlineSpan> _parseInline(String value) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*', dotAll: true);
    int cursor = 0;

    for (final match in pattern.allMatches(value)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: value.substring(cursor, match.start)));
      }
      final boldText = match.group(1);
      if (boldText != null && boldText.isNotEmpty) {
        spans.add(
          TextSpan(
            text: boldText,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < value.length) {
      spans.add(TextSpan(text: value.substring(cursor)));
    }

    if (spans.isEmpty) {
      spans.add(TextSpan(text: value));
    }

    return spans;
  }
}

class _LinksContent extends StatelessWidget {
  final ReaderSelection selection;
  final bool embedded;

  const _LinksContent({required this.selection, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final links = buildExternalDictionaryLinks(selection);
    return ListView.separated(
      primary: embedded ? false : null,
      shrinkWrap: embedded,
      physics: embedded ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.zero,
      itemCount: links.length,
      separatorBuilder: (context, index) =>
          Divider(height: 1, color: colors.divider),
      itemBuilder: (context, index) {
        final link = links[index];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          minTileHeight: 48,
          title: Text(
            link.label,
            style: TextStyle(fontSize: 15, color: colors.text),
          ),
          // The site, not the full lookup URL.
          subtitle: Text(
            link.subtitle ?? link.uri.host.replaceFirst('www.', ''),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: colors.muted),
          ),
          trailing: Icon(
            CupertinoIcons.arrow_up_right_square,
            size: 18,
            color: colors.muted,
          ),
          onTap: () => _launch(link),
        );
      },
    );
  }

  Future<void> _launch(ExternalDictionaryLink link) async {
    if (await canLaunchUrl(link.uri)) {
      final opened = await launchUrl(
        link.uri,
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
    }
    if (link.fallbackUri != null) {
      await launchUrl(link.fallbackUri!, mode: LaunchMode.externalApplication);
    }
  }
}

class _LockedView extends StatelessWidget {
  final String title;
  final String message;

  const _LockedView({required this.title, required this.message});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.lock_fill, size: 30, color: colors.muted),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.5, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComingSoonView extends StatelessWidget {
  final String title;
  final String message;

  const _ComingSoonView({required this.title, required this.message});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.hourglass, size: 30, color: colors.muted),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.5, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const _ErrorView({required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              CupertinoIcons.exclamationmark_circle,
              size: 30,
              color: colors.muted,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.5, color: colors.text),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              TextButton(
                onPressed: onRetry,
                child: Text('Retry', style: TextStyle(color: colors.text)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
