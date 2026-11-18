import '../widgets/passage_selector_status.dart';
import '../widgets/study_tabs.dart';
import '../widgets/search_match_scope.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/dictionary_repository.dart' show segmentationServiceProvider;
import '../data/greek_dictionary_repository.dart'
    show greekSegmentationServiceProvider;
import '../data/latin_dictionary_repository.dart'
    show latinSegmentationServiceProvider;
import '../data/preferences.dart';
import '../data/transcription_provider.dart';
import '../data/reader_bookmarks_provider.dart';
import '../models/book.dart';
import '../models/reader_bookmark.dart';
import '../models/language.dart';
import '../models/verse.dart';
import '../services/segmentation_service.dart';
import '../services/reader_selection_context.dart';
import '../theme/app_theme.dart';
import '../widgets/definition_overlay.dart';
import '../widgets/chapter_swipe.dart';
import '../widgets/paragraph_view.dart';
import '../widgets/settings_sheet.dart';
import '../widgets/reader_guidance.dart';
import '../widgets/verse_widget.dart';
import '../widgets/verse_scroll_view.dart';
import '../widgets/reader_chrome_slide.dart';
import '../widgets/glass_icon_button.dart';
import '../widgets/copybook_cell.dart';

class ReaderScreen extends StatelessWidget {
  final String bookAbbr;
  final int chapter;
  final int initialVerse;
  final String? searchQuery;

  const ReaderScreen({
    super.key,
    required this.bookAbbr,
    required this.chapter,
    this.initialVerse = 1,
    this.searchQuery,
  });

  // The router reuses this screen across books. Each book's page layout
  // (its neighbours and title page) is fixed, so a new book gets new state.
  @override
  Widget build(BuildContext context) => _BookReader(
    key: ValueKey(bookAbbr),
    bookAbbr: bookAbbr,
    chapter: chapter,
    initialVerse: initialVerse,
    searchQuery: searchQuery,
  );
}

class _BookReader extends ConsumerStatefulWidget {
  final String bookAbbr;
  final int chapter;
  final int initialVerse;
  final String? searchQuery;

  const _BookReader({
    super.key,
    required this.bookAbbr,
    required this.chapter,
    required this.initialVerse,
    this.searchQuery,
  });

  @override
  ConsumerState<_BookReader> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<_BookReader> {
  late final PageController _pageController;
  late int _currentChapter;
  late int _scrollTargetChapter;
  late int _scrollTargetVerse;
  ReaderBookmark? _pendingBookmarkRoute;

  final Map<String, List<Segment>> _segmentCache = {};

  // Cross-book swiping
  late final String? _prevBookAbbr;
  late final String? _nextBookAbbr;
  // Pages: [previous book's last chapter], this book's title page
  // (chapter 0), chapters 1…n, [next book's title page].
  late final int _pageOffset; // 1 if prev book exists, else 0

  @override
  void initState() {
    super.initState();
    _currentChapter = widget.chapter;
    _scrollTargetChapter = widget.chapter;
    _scrollTargetVerse = widget.initialVerse;

    final idx = kBookMetadata.indexWhere((m) => m.abbr == widget.bookAbbr);
    _prevBookAbbr = idx > 0 ? kBookMetadata[idx - 1].abbr : null;
    _nextBookAbbr = idx < kBookMetadata.length - 1
        ? kBookMetadata[idx + 1].abbr
        : null;
    _pageOffset = _prevBookAbbr != null ? 1 : 0;

    _pageController = PageController(initialPage: widget.chapter + _pageOffset);
  }

  @override
  void didUpdateWidget(covariant _BookReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookAbbr != widget.bookAbbr ||
        oldWidget.chapter != widget.chapter ||
        oldWidget.initialVerse != widget.initialVerse ||
        oldWidget.searchQuery != widget.searchQuery) {
      _currentChapter = widget.chapter;
      _scrollTargetChapter = widget.chapter;
      _scrollTargetVerse = widget.initialVerse;
      final targetPage = widget.chapter + _pageOffset;
      if (_pageController.hasClients &&
          _pageController.page?.round() != targetPage) {
        _pageController.jumpToPage(targetPage);
      }
    }
  }

  Future<void> _goToBookmark(ReaderBookmark bookmark) async {
    if (bookmark.bookAbbr != widget.bookAbbr) {
      _pendingBookmarkRoute = bookmark;
      final currentBookIndex = kBookMetadata.indexWhere(
        (meta) => meta.abbr == widget.bookAbbr,
      );
      final targetBookIndex = kBookMetadata.indexWhere(
        (meta) => meta.abbr == bookmark.bookAbbr,
      );
      final targetPage = targetBookIndex > currentBookIndex
          ? (_pageController.positions.isEmpty
                ? null
                : _pageController.position.maxScrollExtent)
          : 0.0;
      if (_pageController.hasClients && targetPage != null) {
        await _pageController.animateTo(
          targetPage,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
      if (!mounted) return;
      _pendingBookmarkRoute = null;
      context.go(
        '/bible/book/${bookmark.bookAbbr}/${bookmark.chapter}/${bookmark.verse}',
      );
      return;
    }

    setState(() {
      _scrollTargetChapter = bookmark.chapter;
      _scrollTargetVerse = bookmark.verse;
    });

    final targetPage = bookmark.chapter + _pageOffset;
    if (_pageController.hasClients) {
      await _pageController.animateToPage(
        targetPage,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
    if (mounted) {
      setState(() => _currentChapter = bookmark.chapter);
    }
  }

  @override
  void dispose() {
    WordDefinitionOverlay.hide();
    _pageController.dispose();
    super.dispose();
  }

  List<Segment> _getSegments(Verse verse) {
    final targetLang = ref.read(targetLanguageProvider);
    final key =
        '${targetLang.name}:${verse.bookAbbr}.${verse.chapter}:${verse.verse}';
    if (targetLang == TargetLanguage.latin) {
      final seg = ref.read(latinSegmentationServiceProvider);
      if (seg == null) return _plainSegments(verse);
      return _segmentCache.putIfAbsent(key, () => seg.segment(verse.text));
    }
    if (targetLang == TargetLanguage.ancientGreek) {
      final seg = ref.read(greekSegmentationServiceProvider);
      if (seg == null) return _plainSegments(verse);
      final isOldTestament = bookMetaForAbbr(verse.bookAbbr).isOT;
      return _segmentCache.putIfAbsent(
        key,
        () => seg.segment(verse.text, isOldTestament: isOldTestament),
      );
    }
    final seg = ref.read(segmentationServiceProvider);
    if (seg == null) return _plainSegments(verse);
    return _segmentCache.putIfAbsent(key, () => seg.segment(verse.text));
  }

  List<Segment> _plainSegments(Verse verse) => verse.text.runes
      .map((r) => Segment(text: String.fromCharCode(r)))
      .toList();

  @override
  Widget build(BuildContext context) {
    final showNav =
        ref.watch(readerChromeVisibleProvider) ||
        ref.watch(
          transcriptionProvider.select((state) => state.status.isActive),
        );
    final bibleAsync = ref.watch(bibleRepositoryProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final readingMode = ref.watch(readingModeProvider);
    final fontStyle = ref.watch(fontStyleProvider);
    final fontSize = ref.watch(fontSizeProvider);
    final parallelMode = ref.watch(parallelModeProvider);
    final readerBookmarks = ref.watch(readerBookmarksProvider);
    final activeSeg = switch (targetLang) {
      TargetLanguage.chineseCUV => ref.watch(segmentationServiceProvider),
      TargetLanguage.latin => ref.watch(latinSegmentationServiceProvider),
      TargetLanguage.ancientGreek => ref.watch(
        greekSegmentationServiceProvider,
      ),
      _ => null,
    };
    final colors = AppColors.of(context);

    final fontFamily = fontStyle == ReaderFontStyle.serif
        ? 'NotoSerifSC'
        : 'NotoSansSC';

    return bibleAsync.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: false,
      loading: () => const PassageSelectorStatus(title: 'Reading'),
      error: (_, _) => PassageSelectorStatus(
        title: 'Reading',
        message: 'Could not load the Bible.',
        onRetry: () => ref.invalidate(bibleRepositoryProvider),
      ),
      data: (bible) {
        final targetBook = bible.bookByAbbr(
          widget.bookAbbr,
          targetLang.bibleLanguage,
        );
        if (targetBook == null) {
          return PassageSelectorStatus(
            title: 'Reading',
            message: 'This book is unavailable in this language.',
            onRetry: () => ref.invalidate(bibleRepositoryProvider),
          );
        }

        void settleChapter() {
          if (!mounted || !_pageController.hasClients) return;
          final position = _pageController.page!;
          if ((position - position.round()).abs() > 0.001) return;
          final page = position.round();
          if (_pendingBookmarkRoute != null) return;
          if (_prevBookAbbr != null && page == 0) {
            final previousBook = bible.bookByAbbr(
              _prevBookAbbr,
              targetLang.bibleLanguage,
            );
            if (previousBook == null || previousBook.chapterCount == 0) return;
            context.go(
              '/bible/book/$_prevBookAbbr/${previousBook.chapterCount}/1',
            );
            return;
          }
          final lastPage = targetBook.chapterCount + _pageOffset + 1;
          if (_nextBookAbbr != null && page == lastPage) {
            // Land on the next book's own title page, which looks the same.
            context.go('/bible/book/$_nextBookAbbr/0/1');
            return;
          }
          setState(() => _currentChapter = page - _pageOffset);
        }

        final onTitlePage = _currentChapter == 0;
        final safeChapter = _currentChapter.clamp(1, targetBook.chapterCount);
        final primaryName = targetBook.primaryNameFor(targetLang);
        final englishName = bookMetaForAbbr(
          widget.bookAbbr,
        ).secondaryTitleFor(targetLang);
        final hasDictionary = targetLang.hasDictionary && activeSeg != null;

        // Chapter 0 opens the book without marking a chapter.
        Future<void> openPicker(String abbr, int chapter) async {
          WordDefinitionOverlay.hide();
          final selection = await context.push<(String, int)>(
            '/bible/passage?book=$abbr&chapter=$chapter',
          );
          if (!context.mounted || selection == null) return;
          final (book, picked) = selection;
          if (book == widget.bookAbbr) {
            await _goToBookmark(
              ReaderBookmark(bookAbbr: book, chapter: picked, verse: 1),
            );
          } else {
            context.go('/bible/book/$book/$picked/1');
          }
        }

        Widget chapterPage(
          String abbr,
          Book book,
          int chapter, {
          bool current = true,
        }) {
          final targetVerses = book.chapter(chapter);
          final scrollToVerse = current && chapter == _scrollTargetChapter
              ? _scrollTargetVerse
              : null;
          final searchQuery = current ? widget.searchQuery : null;

          if (readingMode == ReadingMode.verse ||
              (current &&
                  chapter == widget.chapter &&
                  (searchQuery?.isNotEmpty ?? false) &&
                  !targetVerses.any(
                    (verse) =>
                        verse.verse == widget.initialVerse &&
                        searchMatchRanges(verse.text, searchQuery!).isNotEmpty,
                  ))) {
            return SearchMatchScope(
              query: searchQuery ?? '',
              verse: widget.initialVerse,
              chapter: widget.chapter,
              child: _TranslatedVerseListPage(
                bookAbbr: abbr,
                chapter: chapter,
                bible: bible,
                targetVerses: targetVerses,
                hasDictionary: hasDictionary,
                colors: colors,
                fontSize: fontSize,
                fontFamily: fontFamily,
                getSegments: _getSegments,
                initialVerse: scrollToVerse,
                parallelMode: parallelMode,
              ),
            );
          } else {
            return SearchMatchScope(
              query: current && chapter == widget.chapter
                  ? searchQuery ?? ''
                  : '',
              verse: widget.initialVerse,
              chapter: widget.chapter,
              child: ParagraphView(
                targetVerses: targetVerses,
                getSegments: _getSegments,
                hasDictionary: hasDictionary,
                colors: colors,
                fontSize: fontSize,
                fontFamily: fontFamily,
                language: targetLang,
                initialVerse: scrollToVerse,
              ),
            );
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: TextButton(
              onPressed: () =>
                  openPicker(widget.bookAbbr, onTitlePage ? 0 : safeChapter),
              style: TextButton.styleFrom(foregroundColor: colors.text),
              child: Semantics(
                label: onTitlePage ? 'Choose passage' : null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      // On a title page the page itself names the book.
                      child: AnimatedOpacity(
                        opacity: onTitlePage ? 0 : 1,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              onTitlePage
                                  ? primaryName
                                  : '$primaryName $safeChapter',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: fontFamily,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (englishName.isNotEmpty &&
                                englishName != primaryName)
                              Text(
                                englishName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                  color: colors.muted,
                                  letterSpacing: 0.2,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      CupertinoIcons.chevron_down,
                      size: 16,
                      color: colors.accent,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Settings',
                icon: Icon(
                  CupertinoIcons.slider_horizontal_3,
                  size: 20,
                  color: colors.muted,
                ),
                onPressed: () => showSettingsSheet(context),
              ),
              const SizedBox(width: 4),
            ],
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(
                readerBookmarks.isEmpty
                    ? 0.5
                    : StudyTabs.heightFor(context) + 0.5,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (readerBookmarks.isNotEmpty)
                    StudyTabs(
                      bookmarks: readerBookmarks,
                      colors: colors,
                      currentBookAbbr: widget.bookAbbr,
                      currentChapter: onTitlePage ? 0 : safeChapter,
                      onTap: _goToBookmark,
                      onReorder: (oldIndex, newIndex) => ref
                          .read(readerBookmarksProvider.notifier)
                          .reorder(oldIndex, newIndex),
                      onRemove: (bookmark) {
                        final tabs = ref.read(readerBookmarksProvider.notifier);
                        final index = readerBookmarks.indexOf(bookmark);
                        tabs.remove(bookmark);
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: const Text('Pinned tab removed'),
                              behavior: SnackBarBehavior.floating,
                              action: SnackBarAction(
                                label: 'Undo',
                                onPressed: () => tabs.restore(bookmark, index),
                              ),
                            ),
                          );
                      },
                    ),
                  Divider(height: 0.5, thickness: 0.5, color: colors.border),
                ],
              ),
            ),
          ),
          body: Stack(
            children: [
              Column(
                children: [
                  if (!ref.watch(readerGuidanceDismissedProvider))
                    const ReaderGuidance(dismissible: true),
                  Expanded(
                    child: ChapterSwipe(
                      controller: _pageController,
                      onSettled: settleChapter,
                      child: PageView.builder(
                        physics: const NeverScrollableScrollPhysics(),
                        controller: _pageController,
                        itemCount:
                            _pageOffset +
                            1 +
                            targetBook.chapterCount +
                            (_nextBookAbbr != null ? 1 : 0),
                        itemBuilder: (context, index) {
                          // The previous book's last chapter, so arriving
                          // there after the swipe changes nothing on screen.
                          if (_prevBookAbbr != null && index == 0) {
                            final previous = bible.bookByAbbr(
                              _prevBookAbbr,
                              targetLang.bibleLanguage,
                            );
                            if (previous == null ||
                                previous.chapterCount == 0) {
                              return _AdjacentBookPage(
                                abbr: _prevBookAbbr,
                                colors: colors,
                              );
                            }
                            return chapterPage(
                              _prevBookAbbr,
                              previous,
                              previous.chapterCount,
                              current: false,
                            );
                          }
                          if (index == _pageOffset) {
                            return _AdjacentBookPage(
                              abbr: widget.bookAbbr,
                              colors: colors,
                              chapterCount: targetBook.chapterCount,
                              onChapters: () => openPicker(widget.bookAbbr, 0),
                            );
                          }
                          if (_nextBookAbbr != null &&
                              index ==
                                  _pageOffset + 1 + targetBook.chapterCount) {
                            return _AdjacentBookPage(
                              abbr: _nextBookAbbr,
                              colors: colors,
                              onChapters: () => openPicker(_nextBookAbbr, 0),
                              chapterCount: bible
                                  .bookByAbbr(
                                    _nextBookAbbr,
                                    targetLang.bibleLanguage,
                                  )
                                  ?.chapterCount,
                            );
                          }
                          return chapterPage(
                            widget.bookAbbr,
                            targetBook,
                            index - _pageOffset,
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: MediaQuery.paddingOf(context).bottom + 12,
                child: ReaderChromeSlide(
                  hidden: !showNav,
                  child: _ChapterNav(
                    chapter: safeChapter,
                    total: targetBook.chapterCount,
                    colors: colors,
                    onPrev: _currentChapter > 0 || _prevBookAbbr != null
                        ? () async {
                            await _pageController.previousPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                            settleChapter();
                          }
                        : null,
                    onNext:
                        _currentChapter < targetBook.chapterCount ||
                            _nextBookAbbr != null
                        ? () async {
                            await _pageController.nextPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                            settleChapter();
                          }
                        : null,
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

// ── Verse list page ──────────────────────────────────────────────────────────

class _VerseListPage extends StatefulWidget {
  final List<Verse> targetVerses;
  final Map<EnglishBibleVersion, Map<int, Verse>> translations;
  final bool hasDictionary;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;
  final List<Segment> Function(Verse) getSegments;
  final int? initialVerse;
  final bool parallelMode;

  const _VerseListPage({
    required this.targetVerses,
    required this.translations,
    required this.hasDictionary,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
    required this.getSegments,
    this.initialVerse,
    required this.parallelMode,
  });

  @override
  State<_VerseListPage> createState() => _VerseListPageState();
}

class _TranslatedVerseListPage extends ConsumerWidget {
  final BibleRepository bible;
  final String bookAbbr;
  final int chapter;
  final List<Verse> targetVerses;
  final bool hasDictionary;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;
  final List<Segment> Function(Verse) getSegments;
  final int? initialVerse;
  final bool parallelMode;

  const _TranslatedVerseListPage({
    required this.bible,
    required this.bookAbbr,
    required this.chapter,
    required this.targetVerses,
    required this.hasDictionary,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
    required this.getSegments,
    required this.initialVerse,
    required this.parallelMode,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final versions = ref.watch(englishBibleVersionsProvider);
    final translations = <EnglishBibleVersion, Map<int, Verse>>{};
    for (final version in versions) {
      final language = NativeLanguage.english.localBibleLanguageFor(version);
      if (language != null) {
        final book = bible.bookByAbbr(bookAbbr, language);
        final verses = book != null && chapter <= book.chapterCount
            ? book.chapter(chapter)
            : const <Verse>[];
        translations[version] = {
          for (final verse in verses) verse.verse: verse,
        };
      }
    }
    return _VerseListPage(
      targetVerses: targetVerses,
      translations: translations,
      hasDictionary: hasDictionary,
      colors: colors,
      fontSize: fontSize,
      fontFamily: fontFamily,
      getSegments: getSegments,
      initialVerse: initialVerse,
      parallelMode: parallelMode,
    );
  }
}

class _VerseListPageState extends State<_VerseListPage> {
  @override
  Widget build(BuildContext context) {
    final requestedIndex = widget.targetVerses.indexWhere(
      (verse) => verse.verse == (widget.initialVerse ?? 1),
    );
    return VerseScrollView(
      initialIndex: requestedIndex < 0 ? 0 : requestedIndex,
      itemCount: widget.targetVerses.length,
      itemBuilder: (context, i) {
        final verse = widget.targetVerses[i];
        return VerseWidget(
          targetVerse: verse,
          selectionContextBuilder: (selected) => buildChapterSelectionContext(
            verses: widget.targetVerses,
            getSegments: widget.getSegments,
            selected: selected,
          ),
          nativeTranslations: {
            for (final entry in widget.translations.entries)
              entry.key: entry.value[verse.verse],
          },
          segments: widget.hasDictionary
              ? widget.getSegments(verse)
              : _plain(verse),
          tappable: widget.hasDictionary,
          colors: widget.colors,
          fontSize: widget.fontSize,
          fontFamily: widget.fontFamily,
          parallelMode: widget.parallelMode,
        );
      },
    );
  }

  List<Segment> _plain(Verse verse) => verse.text.runes
      .map((r) => Segment(text: String.fromCharCode(r)))
      .toList();
}

// ── Chapter navigation bar ───────────────────────────────────────────────────

class _ChapterNav extends StatelessWidget {
  final int chapter;
  final int total;
  final AppColors colors;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  const _ChapterNav({
    required this.chapter,
    required this.total,
    required this.colors,
    this.onPrev,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GlassIconButton(
          icon: CupertinoIcons.chevron_left,
          symbol: 'chevron.left',
          label: 'Previous chapter',
          onPressed: onPrev,
          colors: colors,
        ),
        GlassIconButton(
          icon: CupertinoIcons.chevron_right,
          symbol: 'chevron.right',
          label: 'Next chapter',
          onPressed: onNext,
          colors: colors,
        ),
      ],
    );
  }
}

// ── Adjacent book transition page ────────────────────────────────────────────

class _AdjacentBookPage extends ConsumerWidget {
  final String abbr;
  final AppColors colors;
  final int? chapterCount;
  final VoidCallback? onChapters;

  const _AdjacentBookPage({
    required this.abbr,
    required this.colors,
    this.chapterCount,
    this.onChapters,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targetLang = ref.watch(targetLanguageProvider);
    final meta = bookMetaForAbbr(abbr);
    final title = meta.titleFor(targetLang);
    final english = meta.secondaryTitleFor(targetLang);
    final characters = title.runes.map(String.fromCharCode).toList();
    final copybook =
        targetLang == TargetLanguage.chineseCUV &&
        characters.isNotEmpty &&
        characters.length <= 10;
    // Up to five characters stand in one column. Longer names (帖撒罗尼迦前书)
    // split into two, read right to left as in vertical print.
    final perColumn = characters.length <= 5
        ? characters.length
        : (characters.length / 2).ceil();
    final cell = characters.length <= 5 ? 64.0 : 56.0;
    final columns = [
      for (var i = 0; i < characters.length; i += perColumn)
        characters.sublist(i, (i + perColumn).clamp(0, characters.length)),
    ];
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: [title, english].where((t) => t.isNotEmpty).join(', '),
            excludeSemantics: true,
            child: copybook
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    textDirection: TextDirection.rtl,
                    children: [
                      for (final (i, column) in columns.indexed) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Column(
                          children: [
                            for (final character in column)
                              CopybookCell(
                                character: character,
                                size: cell,
                                colors: colors,
                              ),
                          ],
                        ),
                      ],
                    ],
                  )
                : Text(
                    title,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w300,
                      color: colors.text,
                    ),
                  ),
          ),
          if (english.isNotEmpty) ...[
            const SizedBox(height: 14),
            ExcludeSemantics(
              child: Text(
                english,
                style: TextStyle(
                  fontSize: 14,
                  letterSpacing: 0.6,
                  color: colors.muted,
                ),
              ),
            ),
          ],
          if (chapterCount != null) ...[
            const SizedBox(height: 4),
            TextButton(
              onPressed: onChapters,
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                disabledForegroundColor: colors.muted,
                minimumSize: const Size(44, 44),
                textStyle: const TextStyle(fontSize: 15),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    chapterCount == 1 ? '1 chapter' : '$chapterCount chapters',
                  ),
                  if (onChapters != null) ...[
                    const SizedBox(width: 2),
                    const Icon(CupertinoIcons.chevron_right, size: 14),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
