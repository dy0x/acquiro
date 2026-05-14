import 'package:flutter/material.dart';

import '../models/reader_selection.dart';
import '../theme/app_theme.dart';

class WordDefinitionOverlay {
  WordDefinitionOverlay._();

  static OverlayEntry? _entry;
  static final _notifier = ValueNotifier<_OverlayData?>(null);

  static void show({
    required BuildContext context,
    required ReaderSelection selection,
    required AppColors colors,
    required String fontFamily,
  }) {
    _notifier.value = _OverlayData(
      selection: selection,
      colors: colors,
      fontFamily: fontFamily,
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

  static void update({
    required ReaderSelection? selection,
  }) {
    if (_entry == null || selection == null) return;
    final prev = _notifier.value;
    if (prev == null) return;
    _notifier.value = _OverlayData(
      selection: selection,
      colors: prev.colors,
      fontFamily: prev.fontFamily,
    );
    _entry!.markNeedsBuild();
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

  const _OverlayData({
    required this.selection,
    required this.colors,
    required this.fontFamily,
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
    _scaleAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack)
        .drive(Tween(begin: 0.85, end: 1.0));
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

    final screen = MediaQuery.of(context).size;
    final safeTop = MediaQuery.of(context).padding.top;
    final selection = _displayedSelection ?? data.selection;
    final colors = data.colors;

    const cardWidth = 320.0;
    const arrowH = 8.0;
    const gap = 16.0;

    final fingerX = selection.anchorPosition.dx;
    final left = (fingerX - cardWidth / 2).clamp(
      12.0,
      screen.width - cardWidth - 12,
    );

    final fingerY = selection.anchorPosition.dy;
    const estimatedCardH = 248.0;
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
          child: _DefinitionCard(
            selection: selection,
            colors: colors,
            fontFamily: data.fontFamily,
          ),
        ),
      ),
    );
  }
}

class _DefinitionCard extends StatelessWidget {
  final ReaderSelection selection;
  final AppColors colors;
  final String fontFamily;

  const _DefinitionCard({
    required this.selection,
    required this.colors,
    required this.fontFamily,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 280),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selection.selectedText,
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
                        style: TextStyle(fontSize: 13, color: colors.muted),
                      ),
                  ],
                ),
              ),
              Divider(height: 1, color: colors.divider),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: selection.glosses
                        .take(6)
                        .toList()
                        .asMap()
                        .entries
                        .map(
                          (e) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${e.key + 1}. ',
                                  style: TextStyle(fontSize: 12, color: colors.muted),
                                ),
                                Expanded(
                                  child: Text(
                                    e.value,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
