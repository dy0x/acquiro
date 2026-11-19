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
import '../widgets/platform_skin.dart';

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

  /// Brings an opened book's heading to the top so its grid is in view.
  /// Runs once its chapters have finished growing; the book that was open
  /// folds shut over the same duration, so the layout has settled and the
  /// heading lands just under the search field.
  void _reveal(String abbr) {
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
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
              Tooltip(
                message: 'Close passage picker',
                child: SkinButton(
                  style: SkinButtonStyle.plain,
                  onPressed: () => context.pop(),
                  child: const Icon(CupertinoIcons.xmark),
                ),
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
                        : Tooltip(
                            message: 'Clear book search',
                            child: SkinButton(
                              style: SkinButtonStyle.plain,
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              child: Icon(
                                CupertinoIcons.xmark,
                                color: colors.muted,
                              ),
                            ),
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
                                  child: _BookRow(
                                    key: ValueKey(
                                      'passage-book-${book.abbreviation}',
                                    ),
                                    name: book.primaryNameFor(language),
                                    reading:
                                        language == TargetLanguage.chineseCUV
                                        ? bookMetaForAbbr(
                                            book.abbreviation,
                                          ).pinyin
                                        : '',
                                    translation: book.secondaryNameFor(
                                      language,
                                    ),
                                    fontFamily: fontFamily,
                                    current: current,
                                    expanded: expanded,
                                    motion: _motion,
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
                                // Chapters grow open and fold shut instead of
                                // appearing all at once.
                                _Expandable(
                                  expanded: expanded,
                                  duration: _motion,
                                  onExpanded: () => _reveal(book.abbreviation),
                                  child: _Chapters(
                                    book: book,
                                    language: language,
                                    selectedChapter: current
                                        ? widget.currentChapter
                                        : null,
                                    selectedKey: _currentChapterKey,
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

/// A book's names: Chinese with its pinyin beneath, and the English name
/// set apart on the right, so the reading and the translation never run
/// together.
class _BookRow extends StatelessWidget {
  final String name;
  final String reading;
  final String translation;
  final String fontFamily;
  final bool current;
  final bool expanded;
  final Duration motion;
  final VoidCallback onTap;

  const _BookRow({
    super.key,
    required this.name,
    required this.reading,
    required this.translation,
    required this.fontFamily,
    required this.current,
    required this.expanded,
    required this.motion,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontFamily: fontFamily,
                        color: current ? colors.accent : colors.text,
                        fontSize: 19,
                        height: 1.25,
                        fontWeight: current ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    if (reading.isNotEmpty)
                      Text(
                        reading,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 13,
                          height: 1.3,
                          letterSpacing: 0.2,
                        ),
                      ),
                  ],
                ),
              ),
              if (translation.isNotEmpty) ...[
                const SizedBox(width: 12),
                // Right-aligned so the English names and chevrons form
                // straight columns down the list.
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      translation,
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.muted, fontSize: 15),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: motion,
                curve: Curves.easeOutCubic,
                child: Icon(
                  CupertinoIcons.chevron_down,
                  size: 16,
                  color: expanded ? colors.accent : colors.verseNumber,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grows its child open and folds it shut in exactly [duration], keeping
/// the child visible while it folds.
class _Expandable extends StatefulWidget {
  final bool expanded;
  final Duration duration;
  final VoidCallback onExpanded;
  final Widget child;

  const _Expandable({
    required this.expanded,
    required this.duration,
    required this.onExpanded,
    required this.child,
  });

  @override
  State<_Expandable> createState() => _ExpandableState();
}

class _ExpandableState extends State<_Expandable>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.expanded ? 1 : 0,
  )..addStatusListener(_statusChanged);

  void _statusChanged(AnimationStatus status) {
    setState(() {});
    // Animation ticks run before layout, so wait for this frame's final
    // sizes, including the book that folded shut in the same tick.
    if (status == AnimationStatus.completed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onExpanded();
      });
    }
  }

  late final _size = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void didUpdateWidget(_Expandable oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    if (widget.expanded != oldWidget.expanded) {
      widget.expanded ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller.isDismissed) return const SizedBox(width: double.infinity);
    return SizeTransition(
      sizeFactor: _size,
      axisAlignment: -1,
      child: FadeTransition(opacity: _size, child: widget.child),
    );
  }
}
