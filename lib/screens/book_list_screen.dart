import 'package:flutter/foundation.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/preferences.dart';
import '../models/book.dart';
import '../models/language.dart';
import '../theme/app_theme.dart';
import '../widgets/passage_selector_status.dart';
import '../widgets/settings_sheet.dart';
import '../widgets/platform_skin.dart';

class BookListScreen extends ConsumerWidget {
  const BookListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bibleAsync = ref.watch(bibleRepositoryProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final colors = AppColors.of(context);

    return bibleAsync.when(
      skipLoadingOnRefresh: false,
      loading: () => const PassageSelectorStatus(title: 'Bible'),
      error: (_, _) => PassageSelectorStatus(
        title: 'Bible',
        message: 'Could not load the Bible.',
        onRetry: () => ref.invalidate(bibleRepositoryProvider),
      ),
      data: (bible) => Scaffold(
        appBar: AppBar(
          title: Text(targetLang == TargetLanguage.chineseCUV ? '圣经' : 'Bible'),
          actions: [
            SkinIconButton(
              icon: CupertinoIcons.slider_horizontal_3,
              size: 20,
              color: colors.muted,
              tooltip: 'Settings',
              onPressed: () => showSettingsSheet(context),
            ),
            const SizedBox(width: 4),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(0.5),
            child: Divider(height: 0.5, thickness: 0.5, color: colors.border),
          ),
        ),
        body: _BookList(bible: bible, targetLang: targetLang, colors: colors),
      ),
    );
  }
}

class _BookList extends StatelessWidget {
  final BibleRepository bible;
  final TargetLanguage targetLang;
  final AppColors colors;

  const _BookList({
    required this.bible,
    required this.targetLang,
    required this.colors,
  });

  String _primaryName(Book book) => book.primaryNameFor(targetLang);

  String _secondaryName(Book book) => book.secondaryNameFor(targetLang);

  @override
  Widget build(BuildContext context) {
    final ot = bible.oldTestament(targetLang.bibleLanguage);
    final nt = bible.newTestament(targetLang.bibleLanguage);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (defaultTargetPlatform == TargetPlatform.iOS) ...[
          SkinGroup(
            label: 'OLD TESTAMENT',
            dividerIndent: 20,
            children: _tiles(context, ot, grouped: true),
          ),
          SkinGroup(
            label: 'NEW TESTAMENT',
            dividerIndent: 20,
            children: _tiles(context, nt, grouped: true),
          ),
        ] else ...[
          _SectionHeader(label: 'OLD TESTAMENT', colors: colors),
          ..._tiles(context, ot),
          _SectionHeader(label: 'NEW TESTAMENT', colors: colors),
          ..._tiles(context, nt),
        ],
        SizedBox(height: MediaQuery.paddingOf(context).bottom + 16),
      ],
    );
  }

  List<Widget> _tiles(
    BuildContext context,
    List<Book> books, {
    bool grouped = false,
  }) => books
      .map(
        (b) => _BookTile(
          book: b,
          primary: _primaryName(b),
          secondary: _secondaryName(b),
          colors: colors,
          grouped: grouped,
        ),
      )
      .toList();
}

class _SectionHeader extends StatelessWidget {
  final String label;
  final AppColors colors;

  const _SectionHeader({required this.label, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 8),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.4,
          color: colors.muted,
        ),
      ),
    );
  }
}

class _BookTile extends StatelessWidget {
  final Book book;
  final String primary;
  final String secondary;
  final AppColors colors;

  /// Inside a [SkinGroup], which draws the separators itself.
  final bool grouped;

  const _BookTile({
    required this.book,
    required this.primary,
    required this.secondary,
    required this.colors,
    this.grouped = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.push('/bible/book/${book.abbreviation}'),
      child: Container(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: grouped
            ? null
            : BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: colors.divider, width: 0.5),
                ),
              ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    primary,
                    style: TextStyle(
                      fontSize: 17,
                      color: colors.text,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  if (secondary.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      secondary,
                      style: TextStyle(fontSize: 12, color: colors.muted),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              CupertinoIcons.chevron_right,
              color: colors.verseNumber,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}
