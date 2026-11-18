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
  final bool focusBooks;

  const PassagePickerScreen({
    super.key,
    required this.currentBookAbbr,
    required this.currentChapter,
    this.focusBooks = false,
  });

  @override
  ConsumerState<PassagePickerScreen> createState() =>
      _PassagePickerScreenState();
}

class _PassagePickerScreenState extends ConsumerState<PassagePickerScreen> {
  final _searchController = TextEditingController();
  // The book button lists books; the chapter button opens this book.
  late String? _expandedBook = widget.focusBooks
      ? null
      : widget.currentBookAbbr;
  String _query = '';
  final _currentBookKey = GlobalKey();
  final _currentChapterKey = GlobalKey();
  final _bookKeys = <String, GlobalKey>{};
  bool _scrolledToCurrentBook = false;

  Duration get _motion => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 260);

  /// Brings an opened book's heading to the top once its chapters have
  /// started to grow, so the grid is in view.
  void _reveal(String abbr) {
    // Wait for any book above to finish folding shut; scrolling earlier
    // aims at a position that then slides up under the search field.
    Future.delayed(_motion + const Duration(milliseconds: 16), () {
      final key = abbr == widget.currentBookAbbr
          ? _currentBookKey
          : _bookKeys[abbr];
      final target = key?.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0,
        duration: _motion,
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Pinyin and English under Chinese names; just the other name otherwise.
  String _bookSubtitle(Book book, TargetLanguage language) {
    final secondary = book.secondaryNameFor(language);
    if (language != TargetLanguage.chineseCUV) return secondary;
    final pinyin = bookMetaForAbbr(book.abbreviation).pinyin;
    return [pinyin, secondary].where((part) => part.isNotEmpty).join(' · ');
  }

  static const _marked = 'āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ';
  static const _plain = 'aaaaeeeeiiiioooouuuuvvvv';

  /// "chuàngshìjì" → "chuangshiji", so typed pinyin finds a book.
  static String _toneless(String pinyin) => String.fromCharCodes(
    pinyin.runes.map((rune) {
      final index = _marked.indexOf(String.fromCharCode(rune));
      return index < 0 ? rune : _plain.codeUnitAt(index);
    }),
  );

  bool _matches(BookMeta meta) {
    final query = _query.trim().toLowerCase();
    if ([
      meta.zh,
      meta.en,
      meta.la,
      meta.grc,
      meta.abbr,
      meta.vplCode,
    ].any((name) => name.toLowerCase().contains(query))) {
      return true;
    }
    String compact(String text) => text.replaceAll(RegExp(r"[\s']"), '');
    return compact(_toneless(meta.pinyin)).contains(compact(_toneless(query)));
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
            final book = _currentBookKey.currentContext;
            if (book != null) {
              Scrollable.ensureVisible(
                book,
                alignment: widget.focusBooks ? 0.3 : 0,
              );
            }
            // A late chapter (Psalm 119) can sit below the fold.
            final chapter = _currentChapterKey.currentContext;
            if (chapter != null) {
              Scrollable.ensureVisible(
                chapter,
                alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
              );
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
                  cursorColor: colors.accent,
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
                                  key: current
                                      ? _currentBookKey
                                      : _bookKeys.putIfAbsent(
                                          book.abbreviation,
                                          GlobalKey.new,
                                        ),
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
                                        _bookSubtitle(book, language).isEmpty
                                        ? null
                                        : Text(
                                            _bookSubtitle(book, language),
                                            style: TextStyle(
                                              color: colors.muted,
                                            ),
                                          ),
                                    trailing: AnimatedRotation(
                                      turns: expanded ? 0.5 : 0,
                                      duration: _motion,
                                      curve: Curves.easeOutCubic,
                                      child: Icon(
                                        CupertinoIcons.chevron_down,
                                        color: expanded
                                            ? colors.accent
                                            : colors.muted,
                                      ),
                                    ),
                                    onTap: () {
                                      FocusScope.of(context).unfocus();
                                      setState(
                                        () => _expandedBook = expanded
                                            ? null
                                            : book.abbreviation,
                                      );
                                      if (!expanded) {
                                        _reveal(book.abbreviation);
                                      }
                                    },
                                  ),
                                ),
                                // Chapters grow open and fold shut instead of
                                // appearing all at once.
                                ClipRect(
                                  child: AnimatedSize(
                                    duration: _motion,
                                    curve: Curves.easeOutCubic,
                                    alignment: Alignment.topCenter,
                                    child: AnimatedSwitcher(
                                      duration: _motion,
                                      child: expanded
                                          ? _Chapters(
                                              key: ValueKey(book.abbreviation),
                                              book: book,
                                              language: language,
                                              selectedChapter: current
                                                  ? widget.currentChapter
                                                  : null,
                                              selectedKey: _currentChapterKey,
                                            )
                                          : const SizedBox(
                                              width: double.infinity,
                                            ),
                                    ),
                                  ),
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
  final GlobalKey selectedKey;

  const _Chapters({
    super.key,
    required this.book,
    required this.language,
    required this.selectedChapter,
    required this.selectedKey,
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
                key: selected ? selectedKey : null,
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
                    backgroundColor: selected
                        ? colors.accentWash
                        : colors.highlight,
                    foregroundColor: selected ? colors.accent : colors.text,
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: selected
                          ? BorderSide(color: colors.accentLine)
                          : BorderSide.none,
                    ),
                    textStyle: TextStyle(
                      fontSize: 16,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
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
