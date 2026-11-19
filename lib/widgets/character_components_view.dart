import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../data/dictionary_repository.dart';
import '../services/character_components.dart';
import '../theme/app_theme.dart';

class CharacterComponentsView extends ConsumerWidget {
  final String text;
  final List<String> wordGlosses;
  const CharacterComponentsView({
    super.key,
    required this.text,
    this.wordGlosses = const [],
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final dictionary = ref.watch(dictionaryRepositoryProvider);
    final characters = selectedHan(text);
    final font = ref.watch(fontStyleProvider) == ReaderFontStyle.serif
        ? 'NotoSerifSC'
        : 'NotoSansSC';
    if (characters.isEmpty) {
      return Text(
        'Select a Chinese character to see its components.',
        style: TextStyle(color: colors.muted),
      );
    }
    return ref
        .watch(characterComponentsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Column(
            children: [
              Text(
                'Component data could not be loaded.',
                style: TextStyle(color: colors.text),
              ),
              TextButton(
                onPressed: () => ref.invalidate(characterComponentsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
          data: (data) => ListView(
            children: [
              if (wordGlosses.isNotEmpty) ...[
                Text(
                  wordGlosses.first,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.muted),
                ),
              ],
              for (final character in characters) ...[
                const SizedBox(height: 20),
                Text(
                  character,
                  style: TextStyle(
                    fontFamily: font,
                    fontSize: 28,
                    color: colors.text,
                  ),
                ),
                if (characters.length > 1)
                  if (dictionary.valueOrNull?.lookup(character)
                      case final entry?)
                    Text(
                      [
                        entry.reading,
                        if (entry.glosses.isNotEmpty) entry.glosses.first,
                      ].where((value) => value.isNotEmpty).join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.muted),
                    ),
                const SizedBox(height: 6),
                if (data.lookup(character) case final parts?) ...[
                  if (parts.parts.every((part) => part == '？'))
                    Text(
                      'Component breakdown unavailable.',
                      style: TextStyle(color: colors.muted),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final part in parts.parts)
                          if (part == '？')
                            Text(
                              '？',
                              style: TextStyle(
                                fontFamily: font,
                                fontSize: 20,
                                color: colors.muted,
                              ),
                            )
                          else
                            OutlinedButton(
                              onPressed: () =>
                                  _showComponent(context, ref, part),
                              child: Text(
                                part == parts.radical
                                    ? '$part · radical'
                                    : part,
                                style: TextStyle(
                                  fontFamily: font,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                      ],
                    ),
                  if (!parts.parts.contains(parts.radical))
                    Text(
                      'Dictionary radical: ${parts.radical}',
                      style: TextStyle(fontFamily: font, color: colors.muted),
                    ),
                  if (parts.partial && parts.parts.any((part) => part != '？'))
                    Text(
                      'Some components are unknown.',
                      style: TextStyle(color: colors.muted),
                    ),
                  if (parts.structure == character)
                    Text(
                      'No smaller parts supplied by the source.',
                      style: TextStyle(color: colors.muted),
                    ),
                ] else ...[
                  Text(
                    'Components unavailable in this dataset.',
                    style: TextStyle(color: colors.muted),
                  ),
                  if (data.radical(character) case final radical?)
                    Text(
                      'Dictionary radical: $radical',
                      style: TextStyle(fontFamily: font, color: colors.muted),
                    ),
                ],
                Divider(color: colors.divider, height: 24),
              ],
            ],
          ),
        );
  }

  void _showComponent(BuildContext context, WidgetRef ref, String component) {
    final dictionary = ref.read(dictionaryRepositoryProvider);
    final entry = dictionary.valueOrNull?.lookup(component);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(component),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Standalone dictionary entry. Its meaning may not explain its role in this character.',
              ),
              const SizedBox(height: 12),
              Text(
                dictionary.isLoading
                    ? 'Dictionary is loading. Please try again.'
                    : dictionary.hasError
                    ? 'Dictionary could not be loaded.'
                    : entry == null
                    ? 'No dictionary entry available for this component.'
                    : [
                        entry.reading,
                        ...entry.dictionaryGlosses,
                      ].where((text) => text.isNotEmpty).join('\n'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
