import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// The reader's location as two joined buttons: the book on the left and
/// the chapter on the right, each opening its own picker.
class PassagePill extends StatelessWidget {
  final String book;
  final String secondary;
  final String chapter;
  final String fontFamily;
  final AppColors colors;
  final VoidCallback onBook;
  final VoidCallback onChapter;

  const PassagePill({
    super.key,
    required this.book,
    required this.secondary,
    required this.chapter,
    required this.fontFamily,
    required this.colors,
    required this.onBook,
    required this.onChapter,
  });

  @override
  Widget build(BuildContext context) {
    const radius = Radius.circular(19);
    Widget segment({
      required Key key,
      required String label,
      required BorderRadius shape,
      required VoidCallback onTap,
      required Widget child,
    }) => Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: colors.groupedFill,
        shape: RoundedRectangleBorder(borderRadius: shape),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(widthFactor: 1, child: child),
            ),
          ),
        ),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: segment(
            key: const ValueKey('reader-book-button'),
            label: [
              'Book',
              book,
              secondary,
            ].where((part) => part.isNotEmpty).join(', '),
            shape: const BorderRadius.horizontal(left: radius),
            onTap: onBook,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  book,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                if (secondary.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      secondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: colors.muted),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 2),
        segment(
          key: const ValueKey('reader-chapter-button'),
          label: 'Chapter $chapter',
          shape: const BorderRadius.horizontal(right: radius),
          onTap: onChapter,
          child: Text(
            chapter,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: colors.text,
            ),
          ),
        ),
      ],
    );
  }
}
