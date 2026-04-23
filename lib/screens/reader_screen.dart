import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/bible_repository.dart';
import '../data/dictionary_repository.dart' show segmentationServiceProvider;
import '../data/preferences.dart';
import '../models/language.dart';
import '../models/verse.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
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
  late int _currentChapter;
  final Map<String, List<Segment>> _segmentCache = {};

  @override
  void initState() {
    super.initState();
    _currentChapter = widget.chapter;
  }

  List<Segment> _getSegments(Verse verse) {
    final seg = ref.read(segmentationServiceProvider);
    if (seg == null) return _plainSegments(verse);
    final key = '${verse.bookAbbr}.${verse.chapter}:${verse.verse}';
    return _segmentCache.putIfAbsent(key, () => seg.segment(verse.text));
  }

  List<Segment> _plainSegments(Verse verse) =>
      verse.text.runes.map((r) => Segment(text: String.fromCharCode(r))).toList();

  void _changeChapter(int ch) {
    setState(() {
      _currentChapter = ch;
      _segmentCache.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final bibleAsync = ref.watch(bibleRepositoryProvider);
    final targetLang = ref.watch(targetLanguageProvider);
    final nativeLang = ref.watch(nativeLanguageProvider);
    final readingMode = ref.watch(readingModeProvider);
    final seg = ref.watch(segmentationServiceProvider);
    final colors = AppColors.of(context);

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
        final targetVerses = targetBook.chapter(safeChapter);
        final nativeVerses = nativeBook?.chapter(safeChapter) ?? [];
        final nativeMap = {for (final v in nativeVerses) v.verse: v};

        final hasDictionary = targetLang.hasDictionary && seg != null;
        final primaryName = targetLang == TargetLanguage.chineseCUV
            ? targetBook.chineseName
            : targetBook.englishName;

        return Scaffold(
          appBar: AppBar(
            title: Text('$primaryName $safeChapter'),
            actions: [
              // Reading mode toggle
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
              Expanded(
                child: readingMode == ReadingMode.verse
                    ? _VerseList(
                        targetVerses: targetVerses,
                        nativeMap: nativeMap,
                        hasDictionary: hasDictionary,
                        colors: colors,
                        getSegments: _getSegments,
                        plainSegments: _plainSegments,
                      )
                    : ParagraphView(
                        targetVerses: targetVerses,
                        getSegments: _getSegments,
                        hasDictionary: hasDictionary,
                        colors: colors,
                      ),
              ),
              _ChapterNav(
                chapter: safeChapter,
                total: targetBook.chapterCount,
                colors: colors,
                onPrev: safeChapter > 1
                    ? () => _changeChapter(safeChapter - 1)
                    : null,
                onNext: safeChapter < targetBook.chapterCount
                    ? () => _changeChapter(safeChapter + 1)
                    : null,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _VerseList extends StatelessWidget {
  final List<Verse> targetVerses;
  final Map<int, Verse> nativeMap;
  final bool hasDictionary;
  final AppColors colors;
  final List<Segment> Function(Verse) getSegments;
  final List<Segment> Function(Verse) plainSegments;

  const _VerseList({
    required this.targetVerses,
    required this.nativeMap,
    required this.hasDictionary,
    required this.colors,
    required this.getSegments,
    required this.plainSegments,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 20),
      itemCount: targetVerses.length,
      itemBuilder: (context, i) {
        final verse = targetVerses[i];
        final segments =
            hasDictionary ? getSegments(verse) : plainSegments(verse);
        return VerseWidget(
          targetVerse: verse,
          nativeVerse: nativeMap[verse.verse],
          segments: segments,
          tappable: hasDictionary,
          colors: colors,
        );
      },
    );
  }
}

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
          Text(
            '$chapter / $total',
            style: TextStyle(
                fontSize: 13, color: colors.muted, fontWeight: FontWeight.w500),
          ),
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
