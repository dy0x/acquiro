import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/preferences.dart';
import '../data/search_results.dart';
import '../models/book.dart';
import '../models/language.dart';
import '../models/verse.dart';
import '../services/esv_service.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_sheet.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;
  List<SearchResultGroup> _results = [];
  String _query = '';
  SearchScope _scope = SearchScope.both;
  bool _loading = false;
  String? _notice;
  int _searchToken = 0;

  @override
  void dispose() {
    _debounce?.cancel();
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

    final includeTarget =
        _scope == SearchScope.target || _scope == SearchScope.both;
    final includeEnglish =
        _scope == SearchScope.english || _scope == SearchScope.both;

    final List<Verse> targetResults = includeTarget
        ? bible.search(query, targetLanguage)
        : const <Verse>[];
    List<Verse> englishResults = const <Verse>[];
    String? notice;

    if (includeEnglish) {
      if (englishVersion == EnglishBibleVersion.esv) {
        final available = ref.read(
          englishVersionAvailableProvider(EnglishBibleVersion.esv),
        );
        if (!available) {
          notice =
              'Enable Premium Features and add your ESV API key in More to search the ESV.';
        } else {
          try {
            englishResults = await ref.read(esvServiceProvider).search(query);
          } catch (_) {
            notice =
                'ESV search failed. Check your API key and network access.';
          }
        }
      } else if (nativeLanguage != null) {
        englishResults = bible.search(query, nativeLanguage);
      }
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
  }

  void _onChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _runSearch(query);
    });
  }

  void _clear() {
    _controller.clear();
    setState(() {
      _query = '';
      _results = [];
      _loading = false;
      _notice = null;
    });
  }

  void _setScope(SearchScope scope) {
    if (_scope == scope) return;
    setState(() => _scope = scope);
    _runSearch(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final targetLang = ref.watch(targetLanguageProvider);
    final englishVersion = ref.watch(englishBibleVersionProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Search'),
        actions: [
          IconButton(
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
                autofocus: true,
                onChanged: _onChanged,
                style: TextStyle(fontSize: 16, color: colors.text),
                decoration: InputDecoration(
                  hintText: targetLang == TargetLanguage.chineseCUV
                      ? '搜索经文或英文...'
                      : 'Search scripture...',
                  hintStyle: TextStyle(color: colors.muted),
                  prefixIcon: Icon(Icons.search, color: colors.muted, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? GestureDetector(
                          onTap: _clear,
                          child: Icon(
                            Icons.cancel,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: _SearchScopePicker(
              colors: colors,
              scope: _scope,
              onChanged: _setScope,
            ),
          ),
          Divider(height: 0.5, thickness: 0.5, color: colors.border),
          if (_notice != null) _SearchNotice(message: _notice!, colors: colors),
          Expanded(
            child: _query.isEmpty
                ? _EmptyState(
                    colors: colors,
                    targetLang: targetLang,
                    scope: _scope,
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
                : _ResultsList(
                    results: _results,
                    query: _query,
                    colors: colors,
                    targetLang: targetLang,
                    englishVersion: englishVersion,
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

class _SearchScopePicker extends StatelessWidget {
  final AppColors colors;
  final SearchScope scope;
  final ValueChanged<SearchScope> onChanged;

  const _SearchScopePicker({
    required this.colors,
    required this.scope,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border, width: 0.5),
      ),
      child: Row(
        children: [
          _ScopeSegment(
            label: 'Target',
            selected: scope == SearchScope.target,
            colors: colors,
            onTap: () => onChanged(SearchScope.target),
          ),
          _ScopeSegment(
            label: 'English',
            selected: scope == SearchScope.english,
            colors: colors,
            onTap: () => onChanged(SearchScope.english),
          ),
          _ScopeSegment(
            label: 'Both',
            selected: scope == SearchScope.both,
            colors: colors,
            onTap: () => onChanged(SearchScope.both),
          ),
        ],
      ),
    );
  }
}

class _ScopeSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final AppColors colors;
  final VoidCallback onTap;

  const _ScopeSegment({
    required this.label,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? colors.text : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? colors.background : colors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultsList extends StatelessWidget {
  final List<SearchResultGroup> results;
  final String query;
  final AppColors colors;
  final TargetLanguage targetLang;
  final EnglishBibleVersion englishVersion;

  const _ResultsList({
    required this.results,
    required this.query,
    required this.colors,
    required this.targetLang,
    required this.englishVersion,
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
          onTap: () => context.push(
            '/bible/book/${result.bookAbbr}/${result.chapter}/${result.verse}',
          ),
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
    final lower = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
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

class _EmptyState extends StatelessWidget {
  final AppColors colors;
  final TargetLanguage targetLang;
  final SearchScope scope;

  const _EmptyState({
    required this.colors,
    required this.targetLang,
    required this.scope,
  });

  @override
  Widget build(BuildContext context) {
    final message = switch (scope) {
      SearchScope.target =>
        targetLang == TargetLanguage.chineseCUV
            ? '搜索当前语言经文'
            : 'Search target scripture',
      SearchScope.english => 'Search English scripture',
      SearchScope.both =>
        targetLang == TargetLanguage.chineseCUV
            ? '搜索当前语言或英文经文'
            : 'Search target or English scripture',
    };

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search, size: 48, color: colors.verseNumber),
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
