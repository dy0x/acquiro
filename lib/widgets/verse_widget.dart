import 'search_match_scope.dart';
import '../data/words_of_jesus.dart';
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart' show Share;

import '../data/preferences.dart';
import '../data/definition_panel_controller.dart';
import '../models/reader_selection.dart';
import '../data/reader_bookmarks_provider.dart';
import '../data/saved_verses_provider.dart';
import '../models/book.dart';
import '../models/reader_bookmark.dart';
import '../models/saved_verse.dart';
import '../models/verse.dart';
import '../models/language.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'tappable_chinese_text.dart';

class VerseWidget extends ConsumerStatefulWidget {
  final Verse targetVerse;
  final Verse? nativeVerse;
  final Map<EnglishBibleVersion, Verse?>? nativeTranslations;
  final List<Segment> segments;
  final DefinitionSelectionContext Function(ReaderSelection)?
  selectionContextBuilder;
  final bool tappable;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;
  final bool parallelMode;

  const VerseWidget({
    super.key,
    required this.targetVerse,
    this.nativeVerse,
    this.nativeTranslations,
    required this.segments,
    this.selectionContextBuilder,
    required this.tappable,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
    this.parallelMode = false,
  });

  @override
  ConsumerState<VerseWidget> createState() => _VerseWidgetState();
}

class _VerseWidgetState extends ConsumerState<VerseWidget>
    with SingleTickerProviderStateMixin {
  bool _showTranslation = false;
  bool _translationBlurred = true;

  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  ProviderSubscription<bool>? _blurTranslationSubscription;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      duration: const Duration(milliseconds: 220),
      vsync: this,
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _blurTranslationSubscription = ref.listenManual<bool>(
      blurTranslationProvider,
      (previous, next) {
        if (next && mounted) {
          setState(() => _translationBlurred = true);
        }
      },
    );
  }

  @override
  void didUpdateWidget(covariant VerseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.targetVerse;
    final current = widget.targetVerse;
    if (previous.bookAbbr != current.bookAbbr ||
        previous.chapter != current.chapter ||
        previous.verse != current.verse) {
      _showTranslation = false;
      _translationBlurred = true;
      _ctrl.reset();
    }
  }

  @override
  void dispose() {
    _blurTranslationSubscription?.close();
    _ctrl.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _showTranslation = !_showTranslation);
    _showTranslation ? _ctrl.forward() : _ctrl.reverse();
  }

  void _toggleTranslationBlur() {
    setState(() => _translationBlurred = !_translationBlurred);
  }

  Future<void> _onVerseNumLongPress() async {
    HapticFeedback.mediumImpact();
    final verse = widget.targetVerse;
    final savedVerse = SavedVerse(
      bookAbbr: verse.bookAbbr,
      chapter: verse.chapter,
      verse: verse.verse,
      text: verse.text,
    );
    final isSaved = ref.read(savedVersesProvider.notifier).isSaved(savedVerse);
    final targetLang = ref.read(targetLanguageProvider);
    final reference =
        '${bookMetaForAbbr(verse.bookAbbr).titleFor(targetLang)} '
        '${verse.chapter}:${verse.verse}';
    final colors = widget.colors;
    final brightness = Theme.of(context).brightness;

    Widget action(String value, String label, {bool destructive = false}) =>
        CupertinoActionSheetAction(
          isDestructiveAction: destructive,
          onPressed: () => Navigator.of(context).pop(value),
          child: Text(
            label,
            style: destructive ? null : TextStyle(color: colors.text),
          ),
        );

    final result = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoTheme(
        data: CupertinoThemeData(brightness: brightness),
        child: CupertinoActionSheet(
          title: Text(reference),
          message: Text(
            verse.text,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: widget.fontFamily, fontSize: 15),
          ),
          actions: [
            action('copy', 'Copy verse'),
            action('share', 'Share'),
            action('bookmarkTab', 'Pin as tab'),
            isSaved
                ? action('save', 'Remove from saved', destructive: true)
                : action('save', 'Save verse'),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel', style: TextStyle(color: colors.text)),
          ),
        ),
      ),
    );

    if (!mounted) return;

    switch (result) {
      case 'copy':
        final targetLang = ref.read(targetLanguageProvider);
        final meta = bookMetaForAbbr(verse.bookAbbr);
        final bookName = meta.titleFor(targetLang);
        final ref2 = '$bookName ${verse.chapter}:${verse.verse}';
        await Clipboard.setData(ClipboardData(text: '$ref2\n${verse.text}'));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Verse copied'),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
        }
      case 'share':
        final targetLangShare = ref.read(targetLanguageProvider);
        final metaShare = bookMetaForAbbr(verse.bookAbbr);
        final bookNameShare = metaShare.titleFor(targetLangShare);
        final shareRef = '$bookNameShare ${verse.chapter}:${verse.verse}';
        await Share.share('$shareRef\n${verse.text}');
      case 'bookmarkTab':
        final added = ref
            .read(readerBookmarksProvider.notifier)
            .add(
              ReaderBookmark(
                bookAbbr: verse.bookAbbr,
                chapter: verse.chapter,
                verse: verse.verse,
              ),
            );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                added
                    ? 'Pinned as a tab above the text'
                    : 'You can pin ${ReaderBookmarksNotifier.maxBookmarks} '
                          'tabs. Remove one to pin another.',
              ),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      case 'save':
        ref.read(savedVersesProvider.notifier).toggle(savedVerse);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isSaved ? 'Removed from saved verses' : 'Verse saved',
              ),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final verse = widget.targetVerse;
    final englishVersion = ref.watch(englishBibleVersionProvider);
    final translations =
        widget.nativeTranslations ??
        {if (widget.nativeVerse != null) englishVersion: widget.nativeVerse};
    final hasTranslation = translations.isNotEmpty;
    final search = SearchMatchScope.of(context);
    final searchQuery =
        search != null &&
            search.chapter == verse.chapter &&
            search.verse == verse.verse
        ? search.query
        : '';
    final englishMatch = translations.values.any(
      (v) => v != null && searchMatchRanges(v.text, searchQuery).isNotEmpty,
    );
    final isParallel = widget.parallelMode;
    final targetLang = ref.watch(targetLanguageProvider);
    final blurTranslation = ref.watch(blurTranslationProvider);
    final englishFontSize = ref.watch(englishFontSizeProvider);

    final scaledFontSize = widget.fontSize * targetLang.fontSizeScale;

    Widget textContent = widget.tappable
        ? TappableChineseText(
            segments: widget.segments,
            selectionContextBuilder: widget.selectionContextBuilder,
            colors: colors,
            fontSize: scaledFontSize,
            fontFamily: widget.fontFamily,
            onTap: (hasTranslation && !isParallel) ? _toggle : () {},
            verseContext: verse.text,
            bookAbbr: verse.bookAbbr,
            chapter: verse.chapter,
            verse: verse.verse,
            language: targetLang,
          )
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: (hasTranslation && !isParallel) ? _toggle : null,
            child: Text(
              verse.text,
              style: TextStyle(
                fontSize: scaledFontSize,
                height: 1.9,
                color: colors.text,
                letterSpacing: 0.1,
                fontFamily: widget.fontFamily,
              ),
            ),
          );

    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPress: _onVerseNumLongPress,
                    child: SizedBox(
                      width: 28,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${verse.verse}',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.verseNumber,
                            fontWeight: FontWeight.w500,
                            height: 1.9,
                          ),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: isParallel && hasTranslation
                        ? Stack(
                            children: [
                              Container(
                                // Full width, so the version tag sits at the
                                // right edge even beside a short line.
                                width: double.infinity,
                                padding: const EdgeInsets.only(right: 36),
                                child: textContent,
                              ),
                              Positioned(
                                top: 2,
                                right: 0,
                                child: Text(
                                  targetLang.shortName,
                                  style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: 0.3,
                                    color: colors.muted,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : textContent,
                  ),
                ],
              ),
              for (final translation in translations.entries)
                isParallel
                    ? Padding(
                        padding: const EdgeInsets.only(
                          left: 42,
                          top: 2,
                          bottom: 8,
                        ),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: blurTranslation
                              ? _toggleTranslationBlur
                              : null,
                          child: Stack(
                            children: [
                              Container(
                                // Full width, so the version tag sits at the
                                // right edge even beside a short line.
                                width: double.infinity,
                                padding: const EdgeInsets.only(right: 36),
                                child: _ParallelTranslationText(
                                  text:
                                      translation.value?.text ??
                                      '${translation.key.shortName} verse unavailable.',
                                  speechRanges: englishSpeechRanges(
                                    translation.key,
                                    translation.value,
                                  ),
                                  speechColor: wordsOfJesusColor(
                                    ref.watch(wordsOfJesusModeProvider),
                                    Theme.of(context).brightness,
                                  ),
                                  query: searchQuery,
                                  fontSize: englishFontSize,
                                  fontFamily: widget.fontFamily,
                                  colors: colors,
                                  blurred:
                                      blurTranslation &&
                                      _translationBlurred &&
                                      !englishMatch,
                                ),
                              ),
                              Positioned(
                                top: 2,
                                right: 0,
                                child: Text(
                                  translation.key.shortName,
                                  style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: 0.3,
                                    color: colors.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeInOut,
                        child: (_showTranslation || englishMatch)
                            ? FadeTransition(
                                opacity: englishMatch
                                    ? const AlwaysStoppedAnimation<double>(1)
                                    : _fade,
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    left: 42,
                                    top: 2,
                                    bottom: 8,
                                  ),
                                  child: SearchMatchText(
                                    speechRanges:
                                        englishSpeechRanges(
                                              translation.key,
                                              translation.value,
                                            )
                                            .map(
                                              (r) => TextRange(
                                                start:
                                                    r.start +
                                                    (translations.length > 1
                                                        ? translation
                                                                  .key
                                                                  .shortName
                                                                  .length +
                                                              3
                                                        : 0),
                                                end:
                                                    r.end +
                                                    (translations.length > 1
                                                        ? translation
                                                                  .key
                                                                  .shortName
                                                                  .length +
                                                              3
                                                        : 0),
                                              ),
                                            )
                                            .toList(),
                                    speechColor: wordsOfJesusColor(
                                      ref.watch(wordsOfJesusModeProvider),
                                      Theme.of(context).brightness,
                                    ),
                                    query: searchQuery,
                                    highlightColor: colors.searchHighlight,
                                    text:
                                        '${translations.length > 1 ? '${translation.key.shortName} · ' : ''}${translation.value?.text ?? 'Verse unavailable.'}',
                                    style: TextStyle(
                                      fontSize: englishFontSize,
                                      fontFamily: widget.fontFamily,
                                      fontFamilyFallback: const ['Arial'],
                                      fontFeatures: latinTextFeatures,
                                      height: 1.6,
                                      color: colors.muted,
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 50,
          child: Semantics(
            button: true,
            label: 'Verse ${verse.verse}',
            hint: hasTranslation && !isParallel
                ? 'Double tap to ${_showTranslation ? 'hide' : 'show'} translation. Long press for verse actions.'
                : 'Long press for verse actions.',
            onTap: hasTranslation && !isParallel
                ? _toggle
                : _onVerseNumLongPress,
            onLongPress: _onVerseNumLongPress,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: hasTranslation && !isParallel ? _toggle : null,
              onLongPress: _onVerseNumLongPress,
              excludeFromSemantics: true,
            ),
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: 20,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: _onVerseNumLongPress,
          ),
        ),
      ],
    );
  }
}

/// English set in the bundled Chinese fonts would otherwise get their
/// full-width curly quotes, leaving a gap after every apostrophe
/// ("Jacob’ s"); `pwid` swaps in proportional punctuation.
const latinTextFeatures = [FontFeature('pwid')];

class _ParallelTranslationText extends StatelessWidget {
  final String query;
  final String text;
  final double fontSize;
  final String fontFamily;
  final AppColors colors;
  final bool blurred;
  final List<TextRange> speechRanges;
  final Color? speechColor;

  const _ParallelTranslationText({
    required this.text,
    required this.fontSize,
    required this.fontFamily,
    required this.colors,
    required this.blurred,
    required this.speechRanges,
    required this.speechColor,
    required this.query,
  });

  @override
  Widget build(BuildContext context) {
    final child = SearchMatchText(
      text: text,
      speechRanges: speechRanges,
      speechColor: speechColor,
      query: query,
      highlightColor: colors.searchHighlight,
      style: TextStyle(
        fontSize: fontSize,
        height: 1.6,
        color: colors.text,
        fontFamily: fontFamily,
        fontFamilyFallback: const ['Arial'],
        fontFeatures: latinTextFeatures,
      ),
    );
    if (!blurred) return child;

    return ClipRect(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 4.5, sigmaY: 4.5),
        child: child,
      ),
    );
  }
}
