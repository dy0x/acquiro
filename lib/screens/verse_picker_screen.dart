import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/preferences.dart';
import '../theme/app_theme.dart';
import '../widgets/passage_selector_status.dart';

class VersePicker extends ConsumerWidget {
  final String bookAbbr;
  final int chapter;

  const VersePicker({super.key, required this.bookAbbr, required this.chapter});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bibleAsync = ref.watch(bibleRepositoryProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final colors = AppColors.of(context);

    return bibleAsync.when(
      skipLoadingOnRefresh: false,
      loading: () => const PassageSelectorStatus(title: 'Select a verse'),
      error: (_, _) => PassageSelectorStatus(
        title: 'Select a verse',
        message: 'Could not load the Bible.',
        onRetry: () => ref.invalidate(bibleRepositoryProvider),
      ),
      data: (bible) {
        final book = bible.bookByAbbr(bookAbbr, targetLang.bibleLanguage);
        if (book == null || book.chapterCount == 0) {
          return PassageSelectorStatus(
            title: 'Select a verse',
            message:
                'This book is unavailable in this language. Go back to choose another book.',
            onRetry: () => ref.invalidate(bibleRepositoryProvider),
          );
        }

        final safeChapter = chapter.clamp(1, book.chapterCount);
        final verses = book.chapter(safeChapter);
        final verseCount = verses.length;

        final primaryName = book.primaryNameFor(targetLang);

        return Scaffold(
          appBar: AppBar(
            title: Text('$primaryName $safeChapter'),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(0.5),
              child: Divider(height: 0.5, thickness: 0.5, color: colors.border),
            ),
          ),
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Text(
                    'Select a verse',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.muted,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                sliver: SliverLayoutBuilder(
                  builder: (context, constraints) => SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: ((constraints.crossAxisExtent + 10) / 54)
                          .floor()
                          .clamp(1, 5),
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1,
                    ),
                    itemCount: verseCount,
                    itemBuilder: (context, index) {
                      final num = index + 1;
                      return _VerseTile(
                        number: num,
                        colors: colors,
                        onTap: () => context.push(
                          '/bible/book/$bookAbbr/$safeChapter/$num',
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _VerseTile extends StatelessWidget {
  final int number;
  final AppColors colors;
  final VoidCallback onTap;

  const _VerseTile({
    required this.number,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Verse $number',
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: colors.border, width: 0.5),
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            '$number',
            style: TextStyle(fontSize: 16, color: colors.text),
          ),
        ),
      ),
    );
  }
}
