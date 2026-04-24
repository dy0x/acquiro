import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/bible_repository.dart';
import '../data/dictionary_repository.dart' show segmentationServiceProvider;
import '../data/preferences.dart';
import '../models/language.dart';
import '../models/verse.dart';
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
  bool _showNav = true;

  final Map<String, List<Segment>> _segmentCache = {};

  @override
  void initState() {
    super.initState();
    _currentChapter = widget.chapter;
    _pageController = PageController(initialPage: widget.chapter - 1);
  }

  @override
  void dispose() {
    WordDefinitionOverlay.hide();
    _pageController.dispose();
    super.dispose();
  }

  List<Segment> _getSegments(Verse verse) {
    final seg = ref.read(segmentationServiceProvider);
    final key = '${verse.bookAbbr}.${verse.chapter}:${verse.verse}';
    if (seg == null) {
      return verse.text.runes
          .map((r) => Segment(text: String.fromCharCode(r)))
          .toList();
    }
    return _segmentCache.putIfAbsent(key, () => seg.segment(verse.text));
  }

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
    final readingMode = ref.watch(readingModeProvider);
    final fontStyle = ref.watch(fontStyleProvider);
    final fontSize = ref.watch(fontSizeProvider);
    final seg = ref.watch(segmentationServiceProvider);
    final colors = AppColors.of(context);

    final fontFamily = fontStyle == ReaderFontStyle.serif ? 'NotoSerifSC' : 'NotoSansSC';

    return bibleAsync.when(
      loading: () => const Scaffold(
          body: Center(child: CircularProgressIndicator(strokeWidth: 1.5))),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (bible) {
        final targetBook =
            bible.bookByAbbr(widget.bookAbbr, targetLang.bibleLanguage);
        final nativeBook =
            bible.bookByAbbr(widget.bookAbbr, nativeLang.bibleLanguage);
        if (targetBook == null) {
          return const Scaffold(body: Center(child: Text('Book not found')));
        }

        final safeChapter = _currentChapter.clamp(1, targetBook.chapterCount);
        final primaryName = targetLang == TargetLanguage.chineseCUV
            ? targetBook.chineseName
            : targetBook.englishName;
        final hasDictionary = targetLang.hasDictionary && seg != null;

        return Scaffold(
          appBar: AppBar(
            title: Text('$primaryName $_currentChapter'),
            actions: [
              IconButton(
                tooltip: 'Settings',
                icon: Icon(Icons.tune_rounded, size: 20, color: colors.muted),
                onPressed: () => showSettingsSheet(context),
              ),
              const SizedBox(width: 4),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(0.5),
              child: Divider(height: 0.5, thickness: 0.5, color: colors.border),
            ),
          ),
          body: Column(
            children: [
              Expanded(
                child: NotificationListener<ScrollUpdateNotification>(
                  onNotification: (n) {
                    _onScrollNotification(n);
                    return false;
                  },
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: targetBook.chapterCount,
                    onPageChanged: (page) {
                      setState(() => _currentChapter = page + 1);
                    },
                    itemBuilder: (context, index) {
                      final chapter = index + 1;
                      final targetVerses = targetBook.chapter(chapter);
                      final nativeVerses =
                          nativeBook?.chapter(chapter) ?? const [];
                      final nativeMap = {
                        for (final v in nativeVerses) v.verse: v
                      };
                      final scrollToVerse =
                          chapter == widget.chapter ? widget.initialVerse : null;

                      if (readingMode == ReadingMode.verse) {
                        return _VerseListPage(
                          targetVerses: targetVerses,
                          nativeMap: nativeMap,
                          hasDictionary: hasDictionary,
                          colors: colors,
                          fontSize: fontSize,
                          fontFamily: fontFamily,
                          getSegments: _getSegments,
                          initialVerse: scrollToVerse,
                        );
                      } else {
                        return ParagraphView(
                          targetVerses: targetVerses,
                          getSegments: _getSegments,
                          hasDictionary: hasDictionary,
                          colors: colors,
                          fontSize: fontSize,
                          fontFamily: fontFamily,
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
                                curve: Curves.easeInOut)
                            : null,
                        onNext: safeChapter < targetBook.chapterCount
                            ? () => _pageController.nextPage(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOut)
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

  const _VerseListPage({
    required this.targetVerses,
    required this.nativeMap,
    required this.hasDictionary,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
    required this.getSegments,
    this.initialVerse,
  });

  @override
  State<_VerseListPage> createState() => _VerseListPageState();
}

class _VerseListPageState extends State<_VerseListPage> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    final target = widget.initialVerse;
    if (target != null && target > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToVerse(target));
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToVerse(int verse) {
    // Approximate: each verse row ≈ fontSize * lineHeight * ~2 lines + vertical padding
    final estimatedRowH = widget.fontSize * 1.9 * 2.2 + 10;
    final offset = (verse - 1) * estimatedRowH;
    _scrollController.animateTo(
      offset.clamp(0.0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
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
          _NavBtn(icon: Icons.arrow_back_ios_rounded, onTap: onPrev, colors: colors),
          Text('$chapter / $total',
              style: TextStyle(
                  fontSize: 13, color: colors.muted, fontWeight: FontWeight.w500)),
          _NavBtn(icon: Icons.arrow_forward_ios_rounded, onTap: onNext, colors: colors),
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
        child: Icon(icon, size: 16,
            color: onTap != null ? colors.text : colors.verseNumber),
      ),
    );
  }
}
