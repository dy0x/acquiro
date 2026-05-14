import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/bible_repository.dart';
import '../data/preferences.dart';
import '../models/book.dart';
import '../models/language.dart';
import '../models/verse.dart';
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
  List<Verse> _results = [];
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      final bible = ref.read(bibleRepositoryProvider).valueOrNull;
      if (bible == null) return;
      final lang = ref.read(targetLanguageProvider).bibleLanguage;
      setState(() {
        _query = q;
        _results = bible.search(q, lang);
      });
    });
  }

  void _clear() {
    _controller.clear();
    setState(() {
      _query = '';
      _results = [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final targetLang = ref.watch(targetLanguageProvider);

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
          // Search bar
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
                      ? '搜索...'
                      : 'Search...',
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
          Divider(height: 0.5, thickness: 0.5, color: colors.border),
          // Results
          Expanded(
            child: _query.isEmpty
                ? _EmptyState(colors: colors, targetLang: targetLang)
                : _results.isEmpty
                ? _NoResults(query: _query, colors: colors)
                : _ResultsList(
                    results: _results,
                    query: _query,
                    colors: colors,
                    targetLang: targetLang,
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Result list ───────────────────────────────────────────────────────────────

class _ResultsList extends StatelessWidget {
  final List<Verse> results;
  final String query;
  final AppColors colors;
  final TargetLanguage targetLang;

  const _ResultsList({
    required this.results,
    required this.query,
    required this.colors,
    required this.targetLang,
  });

  String _ref(Verse v) {
    final meta = bookMetaForAbbr(v.bookAbbr);
    final name = meta.titleFor(targetLang);
    return '$name ${v.chapter}:${v.verse}';
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: results.length + 1,
      itemBuilder: (context, i) {
        if (i == results.length) {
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
        final verse = results[i];
        return InkWell(
          onTap: () => context.push(
            '/bible/book/${verse.bookAbbr}/${verse.chapter}/${verse.verse}',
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
                  _ref(verse),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    color: colors.muted,
                  ),
                ),
                const SizedBox(height: 4),
                _HighlightedText(
                  text: verse.text,
                  query: query,
                  baseStyle: TextStyle(
                    fontSize: 16,
                    height: 1.6,
                    color: colors.text,
                  ),
                  highlightStyle: TextStyle(
                    fontSize: 16,
                    height: 1.6,
                    color: colors.text,
                    backgroundColor: colors.highlight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ── Highlighted text ──────────────────────────────────────────────────────────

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
    final lQuery = query.toLowerCase();
    final spans = <TextSpan>[];
    int start = 0;
    while (true) {
      final idx = lower.indexOf(lQuery, start);
      if (idx == -1) {
        spans.add(TextSpan(text: text.substring(start), style: baseStyle));
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx), style: baseStyle));
      }
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + query.length),
          style: highlightStyle,
        ),
      );
      start = idx + query.length;
    }
    return Text.rich(TextSpan(children: spans));
  }
}

// ── Empty / no-results states ─────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final AppColors colors;
  final TargetLanguage targetLang;

  const _EmptyState({required this.colors, required this.targetLang});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search, size: 48, color: colors.verseNumber),
          const SizedBox(height: 12),
          Text(
            targetLang == TargetLanguage.chineseCUV
                ? '搜索经文'
                : 'Search scripture',
            style: TextStyle(fontSize: 15, color: colors.muted),
          ),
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
