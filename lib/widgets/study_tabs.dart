import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/preferences.dart';
import '../models/book.dart';
import '../models/reader_bookmark.dart';
import '../theme/app_theme.dart';

class StudyTabs extends ConsumerWidget {
  final List<ReaderBookmark> bookmarks;
  final AppColors colors;
  final String currentBookAbbr;
  final int currentChapter;
  final ValueChanged<ReaderBookmark> onTap;
  final ReorderCallback onReorder;
  final ValueChanged<ReaderBookmark> onRemove;

  const StudyTabs({
    super.key,
    required this.bookmarks,
    required this.colors,
    required this.currentBookAbbr,
    required this.currentChapter,
    required this.onTap,
    required this.onReorder,
    required this.onRemove,
  });

  /// Grows with Dynamic Type so labels never clip.
  static double heightFor(BuildContext context) =>
      math.max(64, MediaQuery.textScalerOf(context).scale(12) * 1.4 + 34);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targetLang = ref.watch(targetLanguageProvider);
    return SizedBox(
      height: heightFor(context),
      child: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        itemCount: bookmarks.length,
        onReorderItem: onReorder,
        proxyDecorator: (child, index, animation) => Material(
          color: Colors.transparent,
          child: ScaleTransition(
            scale: Tween<double>(begin: 1, end: 1.04).animate(animation),
            child: child,
          ),
        ),
        itemBuilder: (context, index) {
          final bookmark = bookmarks[index];
          final active =
              bookmark.bookAbbr == currentBookAbbr &&
              bookmark.chapter == currentChapter;
          final meta = bookMetaForAbbr(bookmark.bookAbbr);
          final label =
              '${meta.titleFor(targetLang)} ${bookmark.chapter}:${bookmark.verse}';
          return Padding(
            key: ValueKey(bookmark.key),
            padding: EdgeInsets.only(
              right: index == bookmarks.length - 1 ? 0 : 8,
            ),
            child: ReorderableDelayedDragStartListener(
              index: index,
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: GestureDetector(
                  excludeFromSemantics: true,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(bookmark),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: active ? colors.accentWash : colors.surface,
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(
                        color: active ? colors.accentLine : colors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            CupertinoIcons.pin_fill,
                            size: 14,
                            color: active ? colors.accent : colors.muted,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Semantics(
                          label: 'Open pinned tab, $label',
                          button: true,
                          selected: active,
                          excludeSemantics: true,
                          onTap: () => onTap(bookmark),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: active ? colors.accent : colors.text,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Semantics(
                          label: 'Remove pinned tab, $label',
                          button: true,
                          excludeSemantics: true,
                          onTap: () => onRemove(bookmark),
                          child: IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            visualDensity: VisualDensity.standard,
                            tooltip: 'Remove pinned tab, $label',
                            onPressed: () => onRemove(bookmark),
                            icon: Icon(
                              CupertinoIcons.xmark,
                              size: 16,
                              color: active ? colors.accent : colors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
