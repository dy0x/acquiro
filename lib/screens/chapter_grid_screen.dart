import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/preferences.dart';
import '../models/book.dart';
import '../models/language.dart';
import '../theme/app_theme.dart';
import '../widgets/passage_selector_status.dart';

class ChapterGridScreen extends ConsumerWidget {
  final String bookAbbr;

  const ChapterGridScreen({super.key, required this.bookAbbr});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bibleAsync = ref.watch(bibleRepositoryProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final colors = AppColors.of(context);

    return bibleAsync.when(
      skipLoadingOnRefresh: false,
      loading: () => const PassageSelectorStatus(title: 'Select a chapter'),
      error: (_, _) => PassageSelectorStatus(
        title: 'Select a chapter',
        message: 'Could not load the Bible.',
        onRetry: () => ref.invalidate(bibleRepositoryProvider),
      ),
      data: (bible) {
        final book = bible.bookByAbbr(bookAbbr, targetLang.bibleLanguage);
        if (book == null || book.chapterCount == 0) {
          return PassageSelectorStatus(
            title: 'Select a chapter',
            message:
                'This book is unavailable in this language. Go back to choose another book.',
            onRetry: () => ref.invalidate(bibleRepositoryProvider),
          );
        }
        return _ChapterGrid(book: book, targetLang: targetLang, colors: colors);
      },
    );
  }
}

class _ChapterGrid extends StatelessWidget {
  final Book book;
  final TargetLanguage targetLang;
  final AppColors colors;

  const _ChapterGrid({
    required this.book,
    required this.targetLang,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final primaryName = book.primaryNameFor(targetLang);
    final secondaryName = book.secondaryNameFor(targetLang);

    return Scaffold(
      appBar: AppBar(
        title: Text(primaryName),
        bottom: secondaryName.isNotEmpty
            ? PreferredSize(
                preferredSize: const Size.fromHeight(28),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      secondaryName,
                      style: TextStyle(fontSize: 12, color: colors.muted),
                    ),
                  ),
                ),
              )
            : PreferredSize(
                preferredSize: const Size.fromHeight(0.5),
                child: Divider(
                  height: 0.5,
                  thickness: 0.5,
                  color: colors.border,
                ),
              ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Text(
                'Select a chapter',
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
                itemCount: book.chapterCount,
                itemBuilder: (context, index) {
                  final num = index + 1;
                  return _ChapterTile(
                    number: num,
                    colors: colors,
                    onTap: () =>
                        context.push('/bible/book/${book.abbreviation}/$num'),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChapterTile extends StatelessWidget {
  final int number;
  final AppColors colors;
  final VoidCallback onTap;

  const _ChapterTile({
    required this.number,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Chapter $number',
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
