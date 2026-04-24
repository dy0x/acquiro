import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/preferences.dart';
import '../models/language.dart';
import '../theme/app_theme.dart';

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
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator(strokeWidth: 1.5))),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (bible) {
        final book = bible.bookByAbbr(bookAbbr, targetLang.bibleLanguage);
        if (book == null) return const Scaffold(body: Center(child: Text('Book not found')));

        final safeChapter = chapter.clamp(1, book.chapterCount);
        final verses = book.chapter(safeChapter);
        final verseCount = verses.length;

        final primaryName = targetLang == TargetLanguage.chineseCUV
            ? book.chineseName
            : book.englishName;

        return Scaffold(
          appBar: AppBar(
            title: Text('$primaryName $safeChapter'),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(0.5),
              child: Divider(height: 0.5, thickness: 0.5, color: colors.border),
            ),
          ),
          body: GridView.builder(
            padding: const EdgeInsets.all(20),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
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
                onTap: () => context.push('/book/$bookAbbr/$safeChapter/$num'),
              );
            },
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

  const _VerseTile({required this.number, required this.colors, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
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
    );
  }
}
