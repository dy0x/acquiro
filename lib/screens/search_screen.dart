import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/preferences.dart';
import '../data/search_history_provider.dart';
import '../data/search_results.dart';
import '../models/book.dart';
import '../models/language.dart';
import '../models/verse.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_sheet.dart';
import '../data/search_text.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;
  Timer? _dwell;
  List<SearchResultGroup> _results = [];
  String _query = '';
  bool _loading = false;
  String? _notice;
  int _searchToken = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _dwell?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    final bible = ref.read(bibleRepositoryProvider).valueOrNull;
    if (bible == null) return;

    final targetLanguage = ref.read(targetLanguageProvider).bibleLanguage;
    final englishVersion = ref.read(englishBibleVersionProvider);
    final nativeLanguage = ref
        .read(nativeLanguageProvider)
        .localBibleLanguageFor(englishVersion);
    final searchToken = ++_searchToken;

    if (query.isEmpty) {
      if (!mounted) return;
      setState(() {
        _query = '';
        _results = [];
        _loading = false;
        _notice = null;
      });
      return;
    }

    setState(() {
      _query = query;
      _loading = true;
      _notice = null;
    });

    final targetResults = bible.search(query, targetLanguage);
    List<Verse> englishResults = const <Verse>[];
    String? notice;

    if (nativeLanguage != null) {
      englishResults = bible.search(query, nativeLanguage);
    }

    if (!mounted || searchToken != _searchToken) return;
    setState(() {
      _results = groupSearchResults(
        targetResults: targetResults,
        englishResults: englishResults,
      );
      _loading = false;
      _notice = notice;
    });
    if (_results.isNotEmpty) {
      _dwell = Timer(const Duration(milliseconds: 1500), () {
        if (mounted && searchToken == _searchToken) _record(query);
      });
    }
  }

  void _record(String query) =>
      ref.read(searchHistoryProvider.notifier).add(query);

  void _onChanged(String query) {
    _searchToken++;
    _dwell?.cancel();
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _runSearch(query);
    });
  }

  void _onSubmitted(String query) {
    _debounce?.cancel();
    _dwell?.cancel();
    _record(query);
    _runSearch(query);
  }

  void _searchFromHistory(String query) {
    _controller.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    _onSubmitted(query);
  }

  void _clear() {
    _debounce?.cancel();
    _dwell?.cancel();
    _searchToken++;
    _controller.clear();
    setState(() {
      _query = '';
      _results = [];
      _loading = false;
      _notice = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final targetLang = ref.watch(targetLanguageProvider);
    final englishVersion = ref.watch(englishBibleVersionProvider);
    final history = ref.watch(searchHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Search'),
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
          preferredSize: const Size.fromHeight(0.5),
          child: Divider(height: 0.5, thickness: 0.5, color: colors.border),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Container(
              decoration: BoxDecoration(
                color: colors.surface == colors.background
                    ? colors.divider
                    : colors.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                onChanged: _onChanged,
                onSubmitted: _onSubmitted,
                textInputAction: TextInputAction.search,
                style: TextStyle(fontSize: 16, color: colors.text),
                decoration: InputDecoration(
                  hintText: targetLang == TargetLanguage.chineseCUV
                      ? '搜索经文或英文...'
                      : 'Search scripture...',
                  hintStyle: TextStyle(color: colors.muted),
                  prefixIcon: Icon(
                    CupertinoIcons.search,
                    color: colors.muted,
                    size: 20,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? GestureDetector(
                          onTap: _clear,
                          child: Icon(
                            CupertinoIcons.xmark_circle_fill,
                            color: colors.muted,
                            size: 18,
                          ),
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
          Divider(height: 0.5, thickness: 0.5, color: colors.border),
          if (_notice != null) _SearchNotice(message: _notice!, colors: colors),
          Expanded(
            child: _query.isEmpty
                ? history.isEmpty
                      ? _EmptyState(colors: colors, targetLang: targetLang)
                      : RecentSearches(
                          history: history,
                          colors: colors,
                          targetLang: targetLang,
                          onSelect: _searchFromHistory,
                        )
                : _loading
                ? Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: colors.text,
                    ),
                  )
                : _results.isEmpty
                ? _NoResults(query: _query, colors: colors)
                : SearchResultsList(
                    results: _results,
                    query: _query,
                    colors: colors,
                    targetLang: targetLang,
                    englishVersion: englishVersion,
                    onResultTap: () => _record(_query),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SearchNotice extends StatelessWidget {
  final String message;
  final AppColors colors;

  const _SearchNotice({required this.message, required this.colors});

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

class SearchResultsList extends StatelessWidget {
  final List<SearchResultGroup> results;
  final String query;
  final AppColors colors;
  final TargetLanguage targetLang;
  final EnglishBibleVersion englishVersion;
  final VoidCallback? onResultTap;

  const SearchResultsList({
    super.key,
    required this.results,
    required this.query,
    required this.colors,
    required this.targetLang,
    required this.englishVersion,
    this.onResultTap,
  });

  String _ref(SearchResultGroup result) {
    final meta = bookMetaForAbbr(result.bookAbbr);
    final name = meta.titleFor(targetLang);
    return '$name ${result.chapter}:${result.verse}';
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: results.length + 1,
      itemBuilder: (context, index) {
        if (index == results.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                '${results.length} result${results.length == 1 ? '' : 's'}',
                style: TextStyle(fontSize: 12, color: colors.muted),
              ),
            ),
          );
        }

        final result = results[index];
        return InkWell(
          onTap: () {
            onResultTap?.call();
            context.push(
              Uri(
                path:
                    '/bible/book/${result.bookAbbr}/${result.chapter}/${result.verse}',
                queryParameters: {'search': query},
              ).toString(),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: colors.divider, width: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _ref(result),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    color: colors.muted,
                  ),
                ),
                if (result.targetVerse != null) ...[
                  const SizedBox(height: 8),
                  _ResultSnippet(
                    label: targetLang.shortName,
                    text: result.targetVerse!.text,
                    query: query,
                    colors: colors,
                  ),
                ],
                if (result.englishVerse != null) ...[
                  const SizedBox(height: 8),
                  _ResultSnippet(
                    label: englishVersion.shortName,
                    text: result.englishVerse!.text,
                    query: query,
                    colors: colors,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ResultSnippet extends StatelessWidget {
  final String label;
  final String text;
  final String query;
  final AppColors colors;

  const _ResultSnippet({
    required this.label,
    required this.text,
    required this.query,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: colors.border, width: 0.5),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
              color: colors.muted,
            ),
          ),
        ),
        const SizedBox(height: 6),
        _HighlightedText(
          text: text,
          query: query,
          baseStyle: TextStyle(fontSize: 16, height: 1.6, color: colors.text),
          highlightStyle: TextStyle(
            fontSize: 16,
            height: 1.6,
            color: colors.text,
            backgroundColor: colors.highlight,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _HighlightedText extends StatelessWidget {
  final String text;
  final String query;
  final TextStyle baseStyle;
  final TextStyle highlightStyle;

  const _HighlightedText({
    required this.text,
    required this.query,
    required this.baseStyle,
    required this.highlightStyle,
  });

  @override
  Widget build(BuildContext context) {
    if (query.isEmpty) return Text(text, style: baseStyle);
    final lower = foldSearchText(text);
    final lowerQuery = foldSearchText(query);
    final spans = <TextSpan>[];
    int start = 0;
    while (true) {
      final index = lower.indexOf(lowerQuery, start);
      if (index == -1) {
        spans.add(TextSpan(text: text.substring(start), style: baseStyle));
        break;
      }
      if (index > start) {
        spans.add(
          TextSpan(text: text.substring(start, index), style: baseStyle),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(index, index + query.length),
          style: highlightStyle,
        ),
      );
      start = index + query.length;
    }
    return Text.rich(TextSpan(children: spans));
  }
}

class RecentSearches extends ConsumerStatefulWidget {
  final List<String> history;
  final AppColors colors;
  final TargetLanguage targetLang;
  final ValueChanged<String> onSelect;

  const RecentSearches({
    super.key,
    required this.history,
    required this.colors,
    required this.targetLang,
    required this.onSelect,
  });

  static const collapsedCount = 8;

  @override
  ConsumerState<RecentSearches> createState() => _RecentSearchesState();
}

class _RecentSearchesState extends ConsumerState<RecentSearches> {
  bool _expanded = false;

  SearchHistoryNotifier get _history =>
      ref.read(searchHistoryProvider.notifier);

  Future<void> _confirmClear() async {
    final colors = widget.colors;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoTheme(
        data: CupertinoThemeData(brightness: Theme.of(context).brightness),
        child: CupertinoAlertDialog(
          title: const Text('Clear all recent searches?'),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text('Cancel', style: TextStyle(color: colors.text)),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Clear'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && mounted) _history.clear();
  }

  Future<void> _confirmRemove(String query) async {
    final colors = widget.colors;
    final remove = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheetContext) => CupertinoTheme(
        data: CupertinoThemeData(brightness: Theme.of(context).brightness),
        child: CupertinoActionSheet(
          actions: [
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.of(sheetContext).pop(true),
              child: Text(
                'Remove "$query"',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamilyFallback: ['NotoSansSC']),
              ),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(sheetContext).pop(false),
            child: Text('Cancel', style: TextStyle(color: colors.text)),
          ),
        ),
      ),
    );
    if (remove == true && mounted) _history.remove(query);
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final history = widget.history;
    final overflow = history.length > RecentSearches.collapsedCount;
    final visible = overflow && !_expanded
        ? history.take(RecentSearches.collapsedCount)
        : history;
    final maxChipWidth = MediaQuery.sizeOf(context).width * 0.6;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 200);

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.targetLang == TargetLanguage.chineseCUV
                    ? '最近搜索'
                    : 'Recent searches',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.muted,
                ),
              ),
            ),
            Semantics(
              container: true,
              button: true,
              label: 'Clear all recent searches',
              onTap: _confirmClear,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _confirmClear,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    CupertinoIcons.trash,
                    size: 18,
                    color: colors.muted,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        AnimatedSize(
          duration: duration,
          curve: Curves.easeOut,
          alignment: Alignment.topLeft,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final query in visible)
                _HistoryChip(
                  query: query,
                  colors: colors,
                  maxWidth: maxChipWidth,
                  onTap: () => widget.onSelect(query),
                  onRemove: () => _confirmRemove(query),
                ),
              if (overflow)
                _ExpandButton(
                  expanded: _expanded,
                  colors: colors,
                  duration: duration,
                  onTap: () => setState(() => _expanded = !_expanded),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HistoryChip extends StatelessWidget {
  final String query;
  final AppColors colors;
  final double maxWidth;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _HistoryChip({
    required this.query,
    required this.colors,
    required this.maxWidth,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: query,
      hint: 'Search again',
      onTap: onTap,
      onLongPress: onRemove,
      excludeSemantics: true,
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Remove from recent searches'):
            onRemove,
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onRemove,
        child: Container(
          constraints: BoxConstraints(minHeight: 36, maxWidth: maxWidth),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: colors.groupedFill,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: colors.border, width: 0.5),
          ),
          child: Text(
            query,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              color: colors.text,
              fontFamilyFallback: const ['NotoSansSC'],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandButton extends StatelessWidget {
  final bool expanded;
  final AppColors colors;
  final Duration duration;
  final VoidCallback onTap;

  const _ExpandButton({
    required this.expanded,
    required this.colors,
    required this.duration,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: expanded
          ? 'Show fewer recent searches'
          : 'Show all recent searches',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: colors.groupedFill,
            shape: BoxShape.circle,
            border: Border.all(color: colors.border, width: 0.5),
          ),
          child: AnimatedRotation(
            turns: expanded ? 0.5 : 0,
            duration: duration,
            curve: Curves.easeOut,
            child: Icon(
              CupertinoIcons.chevron_down,
              size: 16,
              color: colors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final AppColors colors;
  final TargetLanguage targetLang;

  const _EmptyState({required this.colors, required this.targetLang});

  @override
  Widget build(BuildContext context) {
    final message = targetLang == TargetLanguage.chineseCUV
        ? '搜索当前语言或英文经文'
        : 'Search target or English scripture';

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CupertinoIcons.search, size: 48, color: colors.verseNumber),
          const SizedBox(height: 12),
          Text(message, style: TextStyle(fontSize: 15, color: colors.muted)),
        ],
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  final String query;
  final AppColors colors;

  const _NoResults({required this.query, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'No results for "$query"',
        style: TextStyle(fontSize: 15, color: colors.muted),
      ),
    );
  }
}
