import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
              Text(
                'Character components · Offline prototype',
                style: TextStyle(
                  color: colors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Structural parts, not explanations of meaning or origin. ？ marks an unknown part.',
                style: TextStyle(color: colors.muted, height: 1.5),
              ),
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
                    'Structure: ${parts.structure}',
                    style: TextStyle(
                      fontFamily: font,
                      fontSize: 18,
                      color: colors.text,
                    ),
                  ),
                  Text(
                    'Dictionary radical: ${parts.radical}',
                    style: TextStyle(fontFamily: font, color: colors.muted),
                  ),
                  if (parts.partial)
                    Text(
                      'Incomplete decomposition in the source.',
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
              TextButton(
                onPressed: () async {
                  final notices = await Future.wait(
                    ['SOURCE.txt', 'COPYING', 'LGPL', 'GPL'].map(
                      (file) => rootBundle.loadString(
                        'assets/data/character_components/$file',
                      ),
                    ),
                  );
                  if (!context.mounted) return;
                  showLicensePage(
                    context: context,
                    applicationName: 'Character components',
                    applicationLegalese: notices.join('\n\n'),
                  );
                },
                child: const Text('Make Me a Hanzi · Source & licenses'),
              ),
            ],
          ),
        );
  }
}
