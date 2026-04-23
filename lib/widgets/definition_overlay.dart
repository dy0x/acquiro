import 'package:flutter/material.dart';

import '../models/dictionary_entry.dart';
import '../theme/app_theme.dart';

/// Manages a non-blocking floating definition card rendered in the app Overlay.
/// The card appears above the pressed word and updates as the finger slides
/// to adjacent words — without ever blocking the text behind it.
class WordDefinitionOverlay {
  WordDefinitionOverlay._();

  static OverlayEntry? _entry;
  static final _notifier = ValueNotifier<_OverlayData?>(null);

  static void show({
    required BuildContext context,
    required DictionaryEntry entry,
    required Offset globalPosition,
    required AppColors colors,
  }) {
    _notifier.value = _OverlayData(
        entry: entry, globalPosition: globalPosition, colors: colors);
    if (_entry == null) {
      _entry = OverlayEntry(
        builder: (_) => _OverlayWidget(notifier: _notifier),
      );
      Overlay.of(context).insert(_entry!);
    } else {
      _entry!.markNeedsBuild();
    }
  }

  static void update({
    required DictionaryEntry? entry,
    required Offset globalPosition,
  }) {
    if (_entry == null || entry == null) return;
    final prev = _notifier.value;
    if (prev == null) return;
    _notifier.value = _OverlayData(
        entry: entry,
        globalPosition: globalPosition,
        colors: prev.colors);
    _entry!.markNeedsBuild();
  }

  static void hide() {
    _entry?.remove();
    _entry = null;
    _notifier.value = null;
  }
}

class _OverlayData {
  final DictionaryEntry entry;
  final Offset globalPosition;
  final AppColors colors;

  const _OverlayData({
    required this.entry,
    required this.globalPosition,
    required this.colors,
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
  DictionaryEntry? _displayedEntry;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        duration: const Duration(milliseconds: 180), vsync: this);
    _scaleAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack)
        .drive(Tween(begin: 0.85, end: 1.0));
    _fadeAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _displayedEntry = widget.notifier.value?.entry;
    _ctrl.forward();
    widget.notifier.addListener(_onUpdate);
  }

  void _onUpdate() {
    if (mounted) setState(() => _displayedEntry = widget.notifier.value?.entry);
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

    final screen = MediaQuery.of(context).size;
    final safeTop = MediaQuery.of(context).padding.top;
    final entry = _displayedEntry ?? data.entry;
    final colors = data.colors;

    const cardWidth = 320.0;
    const arrowH = 8.0;
    const gap = 16.0;

    // Horizontal: centre on finger, clamp to screen
    final fingerX = data.globalPosition.dx;
    double left = (fingerX - cardWidth / 2).clamp(12.0, screen.width - cardWidth - 12);

    // Vertical: try above finger, fall back to below
    final fingerY = data.globalPosition.dy;
    const estimatedCardH = 220.0;
    final showAbove = fingerY - estimatedCardH - arrowH - gap > safeTop + 8;
    final top = showAbove
        ? fingerY - estimatedCardH - arrowH - gap
        : fingerY + arrowH + gap;

    return Positioned(
      left: left,
      top: top,
      width: cardWidth,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: ScaleTransition(
          scale: _scaleAnim,
          alignment: showAbove ? Alignment.bottomCenter : Alignment.topCenter,
          child: _DefinitionCard(entry: entry, colors: colors),
        ),
      ),
    );
  }
}

class _DefinitionCard extends StatelessWidget {
  final DictionaryEntry entry;
  final AppColors colors;

  const _DefinitionCard({required this.entry, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 260),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: word + pinyin
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.term,
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: colors.text)),
                    if (entry.reading.isNotEmpty)
                      Text(entry.reading,
                          style: TextStyle(
                              fontSize: 13,
                              color: colors.muted,
                              fontStyle: FontStyle.italic)),
                  ],
                ),
              ),
              Divider(height: 1, color: colors.divider),
              // Definitions — scrollable
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: entry.glosses
                        .take(6)
                        .toList()
                        .asMap()
                        .entries
                        .map((e) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${e.key + 1}. ',
                                      style: TextStyle(
                                          fontSize: 12, color: colors.muted)),
                                  Expanded(
                                    child: Text(e.value,
                                        style: TextStyle(
                                            fontSize: 15,
                                            color: colors.text,
                                            height: 1.4)),
                                  ),
                                ],
                              ),
                            ))
                        .toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
