import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../models/language.dart';
import '../theme/app_theme.dart';

class ReaderGuidance extends ConsumerWidget {
  final bool dismissible;

  const ReaderGuidance({super.key, this.dismissible = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final paragraph = ref.watch(readingModeProvider) == ReadingMode.paragraph;
    final parallel = ref.watch(parallelModeProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              'Tap a word for its definition. '
              '${paragraph
                  ? 'Switch to verse mode to toggle English with a tap on a verse number, or long press it for actions.'
                  : parallel
                  ? 'English is shown alongside each verse. Long press a verse number for actions. Turn off parallel text to show or hide English by tapping a verse number.'
                  : 'Tap a verse number to show or hide English. Long press it for actions.'}',
              style: TextStyle(color: colors.muted, fontSize: 14, height: 1.4),
            ),
          ),
          if (dismissible)
            IconButton(
              tooltip: 'Dismiss reading hint',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: Icon(CupertinoIcons.xmark, size: 18, color: colors.muted),
              onPressed: () =>
                  ref.read(readerGuidanceDismissedProvider.notifier).state =
                      true,
            ),
        ],
      ),
    );
  }
}
