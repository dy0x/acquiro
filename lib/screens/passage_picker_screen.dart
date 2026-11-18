import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/preferences.dart';
import '../models/book.dart';
import '../models/language.dart';
import '../theme/app_theme.dart';
import '../widgets/passage_selector_status.dart';

/// A local book search and chapter chooser for the reader.
class PassagePickerScreen extends ConsumerStatefulWidget {
  final String currentBookAbbr;
  final int currentChapter;

  const PassagePickerScreen({
    super.key,
    required this.currentBookAbbr,
    required this.currentChapter,
  });

  @override
  ConsumerState<PassagePickerScreen> createState() =>
      _PassagePickerScreenState();
}

class _PassagePickerScreenState extends ConsumerState<PassagePickerScreen> {
  final _searchController = TextEditingController();
  late String? _expandedBook = widget.currentBookAbbr;
  String _query = '';
  final _currentBookKey = GlobalKey();
  bool _scrolledToCurrentBook = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(BookMeta meta) {
    final query = _query.trim().toLowerCase();
    return [
      meta.zh,
      meta.en,
      meta.la,
      meta.grc,
      meta.abbr,
      meta.vplCode,
    ].any((name) => name.toLowerCase().contains(query));
  }

  @override
  Widget build(BuildContext context) {
    final bibleAsync = ref.watch(bibleRepositoryProvider);
    final language = ref.watch(targetLanguageProvider);
    final colors = AppColors.of(context);
    final fontFamily = ref.watch(fontStyleProvider) == ReaderFontStyle.serif
        ? 'NotoSerifSC'
        : 'NotoSansSC';

    return bibleAsync.when(
      skipLoadingOnRefresh: false,
      loading: () => const PassageSelectorStatus(title: 'Choose passage'),
      error: (_, _) => PassageSelectorStatus(
        title: 'Choose passage',
        message: 'Could not load the Bible.',
        onRetry: () => ref.invalidate(bibleRepositoryProvider),
      ),
      data: (bible) {
        final books = <Book>[
          for (final meta in kBookMetadata)
            if (_matches(meta))
              if (bible.bookByAbbr(meta.abbr, language.bibleLanguage)
                  case final Book book when book.chapterCount > 0)
                book,
        ];
        if (!_scrolledToCurrentBook && books.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _scrolledToCurrentBook) return;
            final currentContext = _currentBookKey.currentContext;
            if (currentContext != null) {
              Scrollable.ensureVisible(currentContext, alignment: 0.05);
            }
            _scrolledToCurrentBook = true;
          });
        }
        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: const Text('Choose passage'),
            actions: [
              IconButton(
                tooltip: 'Close passage picker',
                icon: const Icon(CupertinoIcons.xmark),
                onPressed: () => context.pop(),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  style: TextStyle(color: colors.text, fontFamily: fontFamily),
                  cursorColor: colors.text,
                  decoration: InputDecoration(
                    hintText: 'Search books',
                    hintStyle: TextStyle(color: colors.muted),
                    prefixIcon: Icon(
                      CupertinoIcons.search,
                      color: colors.muted,
                    ),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear book search',
                            icon: Icon(
                              CupertinoIcons.xmark,
                              color: colors.muted,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          ),
                    filled: true,
                    fillColor: colors.highlight,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.text),
                    ),
                  ),
                ),
              ),
              Divider(height: 1, color: colors.border),
              Expanded(
                child: books.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _query.trim().isEmpty
                                ? 'No books available in this language.'
                                : 'No books found. Try another name or abbreviation.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.muted, fontSize: 16),
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.only(
                          bottom: MediaQuery.paddingOf(context).bottom + 24,
                        ),
                        child: Column(
                          children: List.generate(books.length, (index) {
                            final book = books[index];
                            final expanded = _expandedBook == book.abbreviation;
                            final current =
                                widget.currentBookAbbr == book.abbreviation;
                            final startsTestament =
                                index == 0 ||
                                books[index - 1].group != book.group;
                            return Column(
                              key: current ? _currentBookKey : null,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (startsTestament)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      24,
                                      20,
                                      8,
                                    ),
                                    child: Text(
                                      book.isOldTestament
                                          ? 'Old Testament'
                                          : 'New Testament',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: colors.muted,
                                      ),
                                    ),
                                  ),
                                Semantics(
                                  expanded: expanded,
                                  selected: current,
                                  child: ListTile(
                                    key: ValueKey(
                                      'passage-book-${book.abbreviation}',
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 4,
                                    ),
                                    title: Text(
                                      book.primaryNameFor(language),
                                      style: TextStyle(
                                        fontFamily: fontFamily,
                                        color: colors.text,
                                        fontSize: 18,
                                        fontWeight: current
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                    subtitle:
                                        book.secondaryNameFor(language).isEmpty
                                        ? null
                                        : Text(
                                            book.secondaryNameFor(language),
                                            style: TextStyle(
                                              color: colors.muted,
                                            ),
                                          ),
                                    trailing: Icon(
                                      expanded
                                          ? CupertinoIcons.chevron_up
                                          : CupertinoIcons.chevron_down,
                                      color: colors.muted,
                                    ),
                                    onTap: () {
                                      FocusScope.of(context).unfocus();
                                      setState(
                                        () => _expandedBook = expanded
                                            ? null
                                            : book.abbreviation,
                                      );
                                    },
                                  ),
                                ),
                                if (expanded)
                                  _Chapters(
                                    book: book,
                                    language: language,
                                    selectedChapter: current
                                        ? widget.currentChapter
                                        : null,
                                  ),
                                Divider(height: 1, color: colors.divider),
                              ],
                            );
                          }),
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

class _Chapters extends StatelessWidget {
  final Book book;
  final TargetLanguage language;
  final int? selectedChapter;

  const _Chapters({
    required this.book,
    required this.language,
    required this.selectedChapter,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final columns = ((constraints.maxWidth - 40) / (56 * textScale))
            .floor()
            .clamp(2, 8);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 48 * textScale,
            ),
            itemCount: book.chapterCount,
            itemBuilder: (context, index) {
              final chapter = index + 1;
              final selected = chapter == selectedChapter;
              return Semantics(
                label: '${book.primaryNameFor(language)}, chapter $chapter',
                button: true,
                selected: selected,
                excludeSemantics: true,
                onTap: () => context.pop((book.abbreviation, chapter)),
                child: TextButton(
                  key: ValueKey(
                    'passage-chapter-${book.abbreviation}-$chapter',
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: selected ? colors.text : colors.highlight,
                    foregroundColor: selected ? colors.background : colors.text,
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(fontSize: 16),
                  ),
                  onPressed: () => context.pop((book.abbreviation, chapter)),
                  child: Text('$chapter'),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
