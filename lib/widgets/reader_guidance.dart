import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../theme/app_theme.dart';

class ReaderGuidance extends ConsumerWidget {
  final bool dismissible;

  const ReaderGuidance({super.key, this.dismissible = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              'Tap any word to look it up. The abc button shows English, '
              'and holding a verse number opens more actions.',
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
