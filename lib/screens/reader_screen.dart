import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/dictionary_repository.dart' show segmentationServiceProvider;
import '../data/greek_dictionary_repository.dart'
    show greekSegmentationServiceProvider;
import '../data/latin_dictionary_repository.dart'
    show latinSegmentationServiceProvider;
import '../data/preferences.dart';
import '../data/reader_bookmarks_provider.dart';
import '../models/book.dart';
import '../models/reader_bookmark.dart';
import '../models/language.dart';
import '../models/verse.dart';
import '../services/esv_service.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import '../widgets/definition_overlay.dart';
import '../widgets/paragraph_view.dart';
import '../widgets/settings_sheet.dart';
import '../widgets/verse_widget.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  final String bookAbbr;
  final int chapter;
  final int initialVerse;

  const ReaderScreen({
    super.key,
    required this.bookAbbr,
    required this.chapter,
    this.initialVerse = 1,
  });

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  late final PageController _pageController;
  late int _currentChapter;
  late int _scrollTargetChapter;
  late int _scrollTargetVerse;
  ReaderBookmark? _pendingBookmarkRoute;
  bool _showNav = true;

  final Map<String, List<Segment>> _segmentCache = {};

  // Cross-book swiping
  late final String? _prevBookAbbr;
  late final String? _nextBookAbbr;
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

    _pageController = PageController(
      initialPage: widget.chapter - 1 + _pageOffset,
    );
  }

  @override
  void didUpdateWidget(covariant ReaderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookAbbr != widget.bookAbbr ||
        oldWidget.chapter != widget.chapter ||
        oldWidget.initialVerse != widget.initialVerse) {
      _currentChapter = widget.chapter;
      _scrollTargetChapter = widget.chapter;
      _scrollTargetVerse = widget.initialVerse;
      _showNav = true;
      final targetPage = widget.chapter - 1 + _pageOffset;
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

    final targetPage = bookmark.chapter - 1 + _pageOffset;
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

  void _onScrollNotification(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical) return;
    final delta = n.scrollDelta ?? 0;
    if (delta > 4 && _showNav) setState(() => _showNav = false);
    if (delta < -4 && !_showNav) setState(() => _showNav = true);
  }

  @override
  Widget build(BuildContext context) {
    final bibleAsync = ref.watch(bibleRepositoryProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final nativeLang = ref.watch(nativeLanguageProvider);
    final englishVersion = ref.watch(englishBibleVersionProvider);
    final readingMode = ref.watch(readingModeProvider);
    final fontStyle = ref.watch(fontStyleProvider);
    final fontSize = ref.watch(fontSizeProvider);
    final parallelMode = ref.watch(parallelModeProvider);
    final readerBookmarks = ref.watch(readerBookmarksProvider);
    final premiumEnglishAvailable = ref.watch(
      englishVersionAvailableProvider(englishVersion),
    );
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
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator(strokeWidth: 1.5)),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (bible) {
        final targetBook = bible.bookByAbbr(
          widget.bookAbbr,
          targetLang.bibleLanguage,
        );
        final nativeBook = bible.bookByAbbr(
          widget.bookAbbr,
          nativeLang.localBibleLanguageFor(englishVersion) ??
              BibleLanguage.englishKjv,
        );
        if (targetBook == null) {
          return const Scaffold(body: Center(child: Text('Book not found')));
        }

        final safeChapter = _currentChapter.clamp(1, targetBook.chapterCount);
        final primaryName = targetBook.primaryNameFor(targetLang);
        final hasDictionary = targetLang.hasDictionary && activeSeg != null;

        return Scaffold(
          body: Column(
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                child: _showNav
                    ? _ReaderTopBar(
                        title: '$primaryName $_currentChapter',
                        colors: colors,
                        bookmarks: readerBookmarks,
                        currentBookAbbr: widget.bookAbbr,
                        currentChapter: safeChapter,
                        onBack: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go(
                              '/bible/book/${widget.bookAbbr}/$safeChapter',
                            );
                          }
                        },
                        onSettings: () => showSettingsSheet(context),
                        onBookmarkTap: _goToBookmark,
                        onBookmarkReorder: (oldIndex, newIndex) => ref
                            .read(readerBookmarksProvider.notifier)
                            .reorder(oldIndex, newIndex),
                        onBookmarkRemove: (bookmark) => ref
                            .read(readerBookmarksProvider.notifier)
                            .remove(bookmark),
                      )
                    : const SizedBox.shrink(),
              ),
              if (englishVersion == EnglishBibleVersion.esv)
                _EsvNotice(
                  colors: colors,
                  message: premiumEnglishAvailable
                      ? 'ESV text is loaded live from the Crossway API and marked as premium in this app.'
                      : 'Enable Premium Features and add your ESV API key in More to use the ESV.',
                ),
              Expanded(
                child: NotificationListener<ScrollUpdateNotification>(
                  onNotification: (n) {
                    _onScrollNotification(n);
                    return false;
                  },
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount:
                        targetBook.chapterCount +
                        _pageOffset +
                        (_nextBookAbbr != null ? 1 : 0),
                    onPageChanged: (page) {
                      if (_prevBookAbbr != null && page == 0) {
                        if (_pendingBookmarkRoute != null) return;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) {
                            context.go('/bible/book/$_prevBookAbbr/1/1');
                          }
                        });
                        return;
                      }
                      final lastPage = targetBook.chapterCount + _pageOffset;
                      if (_nextBookAbbr != null && page == lastPage) {
                        if (_pendingBookmarkRoute != null) return;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) {
                            context.go('/bible/book/$_nextBookAbbr/1/1');
                          }
                        });
                        return;
                      }
                      setState(() => _currentChapter = page - _pageOffset + 1);
                    },
                    itemBuilder: (context, index) {
                      // Boundary pages — show adjacent book name while navigating
                      if (_prevBookAbbr != null && index == 0) {
                        return _AdjacentBookPage(
                          abbr: _prevBookAbbr,
                          colors: colors,
                        );
                      }
                      if (_nextBookAbbr != null &&
                          index == targetBook.chapterCount + _pageOffset) {
                        return _AdjacentBookPage(
                          abbr: _nextBookAbbr,
                          colors: colors,
                        );
                      }
                      final chapter = index - _pageOffset + 1;
                      final targetVerses = targetBook.chapter(chapter);
                      final scrollToVerse = chapter == _scrollTargetChapter
                          ? _scrollTargetVerse
                          : null;

                      if (readingMode == ReadingMode.verse) {
                        if (englishVersion == EnglishBibleVersion.esv) {
                          return _EsvVerseListPage(
                            bookAbbr: widget.bookAbbr,
                            chapter: chapter,
                            targetVerses: targetVerses,
                            hasDictionary: hasDictionary,
                            colors: colors,
                            fontSize: fontSize,
                            fontFamily: fontFamily,
                            getSegments: _getSegments,
                            initialVerse: scrollToVerse,
                            parallelMode: parallelMode,
                            enabled: premiumEnglishAvailable,
                          );
                        }
                        final nativeVerses =
                            (nativeBook != null &&
                                chapter <= nativeBook.chapterCount)
                            ? nativeBook.chapter(chapter)
                            : const <Verse>[];
                        return _VerseListPage(
                          targetVerses: targetVerses,
                          nativeMap: {for (final v in nativeVerses) v.verse: v},
                          hasDictionary: hasDictionary,
                          colors: colors,
                          fontSize: fontSize,
                          fontFamily: fontFamily,
                          getSegments: _getSegments,
                          initialVerse: scrollToVerse,
                          parallelMode: parallelMode,
                        );
                      } else {
                        return ParagraphView(
                          targetVerses: targetVerses,
                          getSegments: _getSegments,
                          hasDictionary: hasDictionary,
                          colors: colors,
                          fontSize: fontSize,
                          fontFamily: fontFamily,
                          language: targetLang,
                        );
                      }
                    },
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                child: _showNav
                    ? _ChapterNav(
                        chapter: safeChapter,
                        total: targetBook.chapterCount,
                        colors: colors,
                        onPrev: safeChapter > 1
                            ? () => _pageController.previousPage(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOut,
                              )
                            : null,
                        onNext: safeChapter < targetBook.chapterCount
                            ? () => _pageController.nextPage(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOut,
                              )
                            : null,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReaderTopBar extends StatelessWidget {
  final String title;
  final AppColors colors;
  final List<ReaderBookmark> bookmarks;
  final String currentBookAbbr;
  final int currentChapter;
  final VoidCallback onBack;
  final VoidCallback onSettings;
  final ValueChanged<ReaderBookmark> onBookmarkTap;
  final ReorderCallback onBookmarkReorder;
  final ValueChanged<ReaderBookmark> onBookmarkRemove;

  const _ReaderTopBar({
    required this.title,
    required this.colors,
    required this.bookmarks,
    required this.currentBookAbbr,
    required this.currentChapter,
    required this.onBack,
    required this.onSettings,
    required this.onBookmarkTap,
    required this.onBookmarkReorder,
    required this.onBookmarkRemove,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        color: colors.background,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: kToolbarHeight,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    icon: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: colors.text,
                    ),
                    onPressed: onBack,
                  ),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                        letterSpacing: -0.3,
                        fontFamily: 'NotoSansSC',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    icon: Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: colors.muted,
                    ),
                    onPressed: onSettings,
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
            if (bookmarks.isNotEmpty)
              _BookmarkTabs(
                bookmarks: bookmarks,
                colors: colors,
                currentBookAbbr: currentBookAbbr,
                currentChapter: currentChapter,
                onTap: onBookmarkTap,
                onReorder: onBookmarkReorder,
                onRemove: onBookmarkRemove,
              ),
            Divider(height: 0.5, thickness: 0.5, color: colors.border),
          ],
        ),
      ),
    );
  }
}

class _BookmarkTabs extends ConsumerWidget {
  final List<ReaderBookmark> bookmarks;
  final AppColors colors;
  final String currentBookAbbr;
  final int currentChapter;
  final ValueChanged<ReaderBookmark> onTap;
  final ReorderCallback onReorder;
  final ValueChanged<ReaderBookmark> onRemove;

  const _BookmarkTabs({
    required this.bookmarks,
    required this.colors,
    required this.currentBookAbbr,
    required this.currentChapter,
    required this.onTap,
    required this.onReorder,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targetLang = ref.watch(targetLanguageProvider);
    return SizedBox(
      height: 48,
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
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(bookmark),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: active ? colors.text : colors.surface,
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(
                      color: active ? colors.text : colors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.push_pin_rounded,
                        size: 14,
                        color: active ? colors.background : colors.muted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: active ? colors.background : colors.text,
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onRemove(bookmark),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: active ? colors.background : colors.muted,
                          ),
                        ),
                      ),
                    ],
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

// ── Verse list page ──────────────────────────────────────────────────────────

class _VerseListPage extends StatefulWidget {
  final List<Verse> targetVerses;
  final Map<int, Verse> nativeMap;
  final bool hasDictionary;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;
  final List<Segment> Function(Verse) getSegments;
  final int? initialVerse;
  final bool parallelMode;

  const _VerseListPage({
    required this.targetVerses,
    required this.nativeMap,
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

class _EsvVerseListPage extends ConsumerWidget {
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
  final bool enabled;

  const _EsvVerseListPage({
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
    required this.enabled,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!enabled) {
      return _VerseListPage(
        targetVerses: targetVerses,
        nativeMap: const {},
        hasDictionary: hasDictionary,
        colors: colors,
        fontSize: fontSize,
        fontFamily: fontFamily,
        getSegments: getSegments,
        initialVerse: initialVerse,
        parallelMode: parallelMode,
      );
    }

    final esvAsync = ref.watch(
      esvChapterProvider(
        EsvChapterRequest(bookAbbr: bookAbbr, chapter: chapter),
      ),
    );
    return esvAsync.when(
      data: (nativeVerses) => _VerseListPage(
        targetVerses: targetVerses,
        nativeMap: {for (final v in nativeVerses) v.verse: v},
        hasDictionary: hasDictionary,
        colors: colors,
        fontSize: fontSize,
        fontFamily: fontFamily,
        getSegments: getSegments,
        initialVerse: initialVerse,
        parallelMode: parallelMode,
      ),
      loading: () => _VerseListPage(
        targetVerses: targetVerses,
        nativeMap: const {},
        hasDictionary: hasDictionary,
        colors: colors,
        fontSize: fontSize,
        fontFamily: fontFamily,
        getSegments: getSegments,
        initialVerse: initialVerse,
        parallelMode: parallelMode,
      ),
      error: (error, _) => Stack(
        children: [
          _VerseListPage(
            targetVerses: targetVerses,
            nativeMap: const {},
            hasDictionary: hasDictionary,
            colors: colors,
            fontSize: fontSize,
            fontFamily: fontFamily,
            getSegments: getSegments,
            initialVerse: initialVerse,
            parallelMode: parallelMode,
          ),
          Positioned(
            left: 16,
            right: 16,
            top: 8,
            child: _EsvNotice(
              colors: colors,
              message: 'ESV failed to load for this chapter.',
            ),
          ),
        ],
      ),
    );
  }
}

class _VerseListPageState extends State<_VerseListPage> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    final target = widget.initialVerse;
    if (target != null && target > 1) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToVerse(target),
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _VerseListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.initialVerse;
    if (target != null && target != oldWidget.initialVerse) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToVerse(target),
      );
    }
  }

  void _scrollToVerse(int verse) {
    if (!_scrollController.hasClients) return;
    final estimatedRowH = widget.fontSize * 1.9 * 2.2 + 10;
    final offset = (verse - 1) * estimatedRowH;
    _scrollController.animateTo(
      offset.clamp(0.0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 20),
      itemCount: widget.targetVerses.length,
      itemBuilder: (context, i) {
        final verse = widget.targetVerses[i];
        return VerseWidget(
          targetVerse: verse,
          nativeVerse: widget.nativeMap[verse.verse],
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
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border, width: 0.5)),
        color: colors.background,
      ),
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 14,
        bottom: MediaQuery.of(context).padding.bottom + 14,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _NavBtn(
            icon: Icons.arrow_back_ios_rounded,
            onTap: onPrev,
            colors: colors,
          ),
          Text(
            '$chapter / $total',
            style: TextStyle(
              fontSize: 13,
              color: colors.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
          _NavBtn(
            icon: Icons.arrow_forward_ios_rounded,
            onTap: onNext,
            colors: colors,
          ),
        ],
      ),
    );
  }
}

class _NavBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final AppColors colors;

  const _NavBtn({required this.icon, this.onTap, required this.colors});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(
          icon,
          size: 16,
          color: onTap != null ? colors.text : colors.verseNumber,
        ),
      ),
    );
  }
}

// ── Adjacent book transition page ────────────────────────────────────────────

class _AdjacentBookPage extends ConsumerWidget {
  final String abbr;
  final AppColors colors;

  const _AdjacentBookPage({required this.abbr, required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targetLang = ref.watch(targetLanguageProvider);
    final meta = bookMetaForAbbr(abbr);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            meta.titleFor(targetLang),
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w300,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            meta.secondaryTitleFor(targetLang),
            style: TextStyle(fontSize: 14, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _EsvNotice extends StatelessWidget {
  final AppColors colors;
  final String message;

  const _EsvNotice({required this.colors, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.border, width: 0.5)),
      ),
      child: Text(
        message,
        style: TextStyle(fontSize: 12, color: colors.muted, height: 1.4),
      ),
    );
  }
}
