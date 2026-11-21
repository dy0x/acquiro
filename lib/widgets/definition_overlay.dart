import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../models/language.dart';
import 'chinese_tone_spans.dart';

import '../models/reader_selection.dart';
import '../theme/app_theme.dart';
import 'word_frequency_view.dart';

class WordDefinitionOverlay {
  WordDefinitionOverlay._();

  static OverlayEntry? _entry;
  static final _notifier = ValueNotifier<_OverlayData?>(null);

  static void show({
    required BuildContext context,
    required ReaderSelection selection,
    required AppColors colors,
    required String fontFamily,
    required bool canMovePrevious,
    required bool canMoveNext,
    VoidCallback? onMovePrevious,
    VoidCallback? onMoveNext,
    VoidCallback? onExpand,
  }) {
    _notifier.value = _OverlayData(
      selection: selection,
      colors: colors,
      fontFamily: fontFamily,
      canMovePrevious: canMovePrevious,
      canMoveNext: canMoveNext,
      onMovePrevious: onMovePrevious,
      onMoveNext: onMoveNext,
      onExpand: onExpand,
    );
    if (_entry == null) {
      _entry = OverlayEntry(
        builder: (_) => _OverlayWidget(notifier: _notifier),
      );
      Overlay.of(context).insert(_entry!);
    } else {
      _entry!.markNeedsBuild();
    }
  }

  static void hide() {
    _entry?.remove();
    _entry = null;
    _notifier.value = null;
  }
}

class _OverlayData {
  final ReaderSelection selection;
  final AppColors colors;
  final String fontFamily;
  final bool canMovePrevious;
  final bool canMoveNext;
  final VoidCallback? onMovePrevious;
  final VoidCallback? onMoveNext;
  final VoidCallback? onExpand;

  const _OverlayData({
    required this.selection,
    required this.colors,
    required this.fontFamily,
    required this.canMovePrevious,
    required this.canMoveNext,
    this.onMovePrevious,
    this.onMoveNext,
    this.onExpand,
  });
}

class _OverlayWidget extends StatefulWidget {
  final ValueNotifier<_OverlayData?> notifier;

  const _OverlayWidget({required this.notifier});

  @override
  State<_OverlayWidget> createState() => _OverlayWidgetState();
}

class _OverlayWidgetState extends State<_OverlayWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;
  ReaderSelection? _displayedSelection;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      duration: const Duration(milliseconds: 180),
      vsync: this,
    );
    _scaleAnim = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOutCubic,
    ).drive(Tween(begin: 0.85, end: 1.0));
    _fadeAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _displayedSelection = widget.notifier.value?.selection;
    _ctrl.forward();
    widget.notifier.addListener(_onUpdate);
  }

  void _onUpdate() {
    if (mounted) {
      setState(() => _displayedSelection = widget.notifier.value?.selection);
    }
  }

  @override
  void dispose() {
    widget.notifier.removeListener(_onUpdate);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.notifier.value;
    if (data == null) return const SizedBox.shrink();

    final media = MediaQuery.of(context);
    final screen = media.size;
    final selection = _displayedSelection ?? data.selection;
    final colors = data.colors;
    final safeLeft = media.padding.left + 12;
    final safeRight = screen.width - media.padding.right - 12;
    final safeTop = media.padding.top + 8;
    final safeBottom =
        screen.height -
        math.max(media.padding.bottom, media.viewInsets.bottom) -
        8;
    final cardWidth = math.min(320.0, math.max(0.0, safeRight - safeLeft));
    final cardHeight = math.min(220.0, math.max(0.0, safeBottom - safeTop));
    final left = (selection.anchorPosition.dx - cardWidth / 2).clamp(
      safeLeft,
      math.max(safeLeft, safeRight - cardWidth),
    );
    final showAbove = selection.anchorPosition.dy - cardHeight - 16 >= safeTop;
    final top =
        (showAbove
                ? selection.anchorPosition.dy - cardHeight - 16
                : selection.anchorPosition.dy + 16)
            .clamp(safeTop, math.max(safeTop, safeBottom - cardHeight));

    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: WordDefinitionOverlay.hide,
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            left: left.toDouble(),
            top: top.toDouble(),
            width: cardWidth,
            height: cardHeight,
            child: FadeTransition(
              opacity: _fadeAnim,
              child: ScaleTransition(
                scale: _scaleAnim,
                alignment: showAbove
                    ? Alignment.bottomCenter
                    : Alignment.topCenter,
                child: _DefinitionCard(
                  selection: selection,
                  colors: colors,
                  fontFamily: data.fontFamily,
                  onExpand: data.onExpand,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DefinitionCard extends ConsumerStatefulWidget {
  final ReaderSelection selection;
  final AppColors colors;
  final String fontFamily;
  final VoidCallback? onExpand;

  const _DefinitionCard({
    required this.selection,
    required this.colors,
    required this.fontFamily,
    this.onExpand,
  });

  @override
  ConsumerState<_DefinitionCard> createState() => _DefinitionCardState();
}

class _DefinitionCardState extends ConsumerState<_DefinitionCard> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selection = widget.selection;
    final colors = widget.colors;
    final fontFamily = widget.fontFamily;
    final onExpand = widget.onExpand;
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 220),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(40),
              blurRadius: 20,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onExpand,
                  onVerticalDragEnd: (details) {
                    if ((details.primaryVelocity ?? 0) < -180) {
                      onExpand?.call();
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text.rich(
                                ref.watch(toneColoringProvider) &&
                                        selection.language ==
                                            TargetLanguage.chineseCUV
                                    ? chineseToneSpan(
                                        text: selection.selectedText,
                                        entry: selection.entry,
                                        colors: colors,
                                      )
                                    : TextSpan(text: selection.selectedText),
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w600,
                                  color: colors.text,
                                  fontFamily: fontFamily,
                                ),
                              ),
                              if (selection.reading.isNotEmpty)
                                Text(
                                  selection.reading,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: colors.muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (selection.frequencies.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            alignment: WrapAlignment.end,
                            children: selection.frequencies
                                .map(
                                  (frequency) => WordFrequencyView(
                                    frequency: frequency,
                                    colors: colors,
                                    compact: true,
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: colors.divider),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: selection.glosses
                        .toList()
                        .asMap()
                        .entries
                        .map(
                          (entry) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${entry.key + 1}. ',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.muted,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    entry.value,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: colors.text,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
