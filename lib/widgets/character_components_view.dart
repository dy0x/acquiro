import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../services/character_components.dart';
import '../theme/app_theme.dart';

class CharacterComponentsView extends ConsumerWidget {
  final String text;
  const CharacterComponentsView({super.key, required this.text});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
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
                const SizedBox(height: 6),
                if (data.lookup(character) case final parts?) ...[
                  Text(
                    'Components: ${parts.parts.join(' · ')}',
                    style: TextStyle(
                      fontFamily: font,
                      fontSize: 20,
                      color: colors.text,
                    ),
                  ),
                  Text(
                    'Dictionary radical: ${parts.radical}',
                    style: TextStyle(fontFamily: font, color: colors.muted),
                  ),
                  if (parts.partial)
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
}
