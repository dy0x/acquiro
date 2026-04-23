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
import '../widgets/verse_widget.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  final String bookAbbr;
  final int chapter;

  const ReaderScreen({super.key, required this.bookAbbr, required this.chapter});

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  late final PageController _pageController;
  late int _currentChapter;
  bool _showNav = true;

  // Global segment cache across all chapters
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

    final fontFamily = fontStyle == ReaderFontStyle.serif ? 'Songti SC' : null;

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
                tooltip: readingMode == ReadingMode.verse
                    ? 'Paragraph mode'
                    : 'Verse mode',
                icon: Icon(
                  readingMode == ReadingMode.verse
                      ? Icons.format_align_justify_rounded
                      : Icons.format_list_numbered_rounded,
                  size: 20,
                  color: colors.muted,
                ),
                onPressed: () => ref.read(readingModeProvider.notifier).state =
                    readingMode == ReadingMode.verse
                        ? ReadingMode.paragraph
                        : ReadingMode.verse,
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
              // Font controls toolbar
              _FontToolbar(colors: colors),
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
                      // Update appbar title
                    },
                    itemBuilder: (context, index) {
                      final chapter = index + 1;
                      final targetVerses = targetBook.chapter(chapter);
                      final nativeVerses =
                          nativeBook?.chapter(chapter) ?? const [];
                      final nativeMap = {
                        for (final v in nativeVerses) v.verse: v
                      };

                      if (readingMode == ReadingMode.verse) {
                        return _VerseListPage(
                          targetVerses: targetVerses,
                          nativeMap: nativeMap,
                          hasDictionary: hasDictionary,
                          colors: colors,
                          fontSize: fontSize,
                          fontFamily: fontFamily,
                          getSegments: _getSegments,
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
              // Auto-hiding chapter nav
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

// ── Font controls toolbar ────────────────────────────────────────────────────

class _FontToolbar extends ConsumerWidget {
  final AppColors colors;

  const _FontToolbar({required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontSize = ref.watch(fontSizeProvider);
    final fontStyle = ref.watch(fontStyleProvider);
    final isSans = fontStyle == ReaderFontStyle.sans;

    return Container(
      height: 38,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border, width: 0.5)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          // Font size
          _ToolbarBtn(
            icon: Icons.remove,
            onTap: fontSize > 14
                ? () => ref.read(fontSizeProvider.notifier).state = fontSize - 2
                : null,
            colors: colors,
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 32,
            child: Text(
              '${fontSize.toInt()}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colors.muted),
            ),
          ),
          const SizedBox(width: 4),
          _ToolbarBtn(
            icon: Icons.add,
            onTap: fontSize < 32
                ? () => ref.read(fontSizeProvider.notifier).state = fontSize + 2
                : null,
            colors: colors,
          ),
          // Separator
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Container(width: 0.5, height: 18, color: colors.border),
          ),
          // Font style toggle
          GestureDetector(
            onTap: () => ref.read(fontStyleProvider.notifier).state =
                isSans ? ReaderFontStyle.serif : ReaderFontStyle.sans,
            child: Row(
              children: [
                Text(
                  'Sans',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        isSans ? FontWeight.w600 : FontWeight.w400,
                    color: isSans ? colors.text : colors.muted,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text('·',
                      style: TextStyle(fontSize: 12, color: colors.verseNumber)),
                ),
                Text(
                  'Serif',
                  style: TextStyle(
                    fontSize: 12,
                    fontFamily: 'Songti SC',
                    fontWeight:
                        !isSans ? FontWeight.w600 : FontWeight.w400,
                    color: !isSans ? colors.text : colors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolbarBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final AppColors colors;

  const _ToolbarBtn({required this.icon, this.onTap, required this.colors});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Icon(icon, size: 16,
          color: onTap != null ? colors.text : colors.verseNumber),
    );
  }
}

// ── Verse list page ──────────────────────────────────────────────────────────

class _VerseListPage extends StatelessWidget {
  final List<Verse> targetVerses;
  final Map<int, Verse> nativeMap;
  final bool hasDictionary;
  final AppColors colors;
  final double fontSize;
  final String? fontFamily;
  final List<Segment> Function(Verse) getSegments;

  const _VerseListPage({
    required this.targetVerses,
    required this.nativeMap,
    required this.hasDictionary,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
    required this.getSegments,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 20),
      itemCount: targetVerses.length,
      itemBuilder: (context, i) {
        final verse = targetVerses[i];
        return VerseWidget(
          targetVerse: verse,
          nativeVerse: nativeMap[verse.verse],
          segments: hasDictionary ? getSegments(verse) : _plain(verse),
          tappable: hasDictionary,
          colors: colors,
          fontSize: fontSize,
          fontFamily: fontFamily,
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
              colors: colors),
          Text('$chapter / $total',
              style: TextStyle(
                  fontSize: 13,
                  color: colors.muted,
                  fontWeight: FontWeight.w500)),
          _NavBtn(
              icon: Icons.arrow_forward_ios_rounded,
              onTap: onNext,
              colors: colors),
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
