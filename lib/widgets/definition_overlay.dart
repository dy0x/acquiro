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
      curve: Curves.easeOutBack,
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

    final screen = MediaQuery.of(context).size;
    final safeTop = MediaQuery.of(context).padding.top;
    final selection = _displayedSelection ?? data.selection;
    final colors = data.colors;

    const cardWidth = 320.0;
    const arrowH = 8.0;
    const gap = 16.0;
    const verticalOffset = 12.0;

    final fingerX = selection.anchorPosition.dx;
    final left = (fingerX - cardWidth / 2).clamp(
      12.0,
      screen.width - cardWidth - 12,
    );

    final fingerY = selection.anchorPosition.dy;
    const estimatedCardH = 284.0;
    final showAbove = fingerY - estimatedCardH - arrowH - gap > safeTop + 8;
    final top = showAbove
        ? fingerY - estimatedCardH - arrowH - gap + verticalOffset
        : fingerY + arrowH + gap + verticalOffset;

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
            left: left,
            top: top,
            width: cardWidth,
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
                  canMovePrevious: data.canMovePrevious,
                  canMoveNext: data.canMoveNext,
                  onMovePrevious: data.onMovePrevious,
                  onMoveNext: data.onMoveNext,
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

class _DefinitionCard extends StatelessWidget {
  final ReaderSelection selection;
  final AppColors colors;
  final String fontFamily;
  final bool canMovePrevious;
  final bool canMoveNext;
  final VoidCallback? onMovePrevious;
  final VoidCallback? onMoveNext;
  final VoidCallback? onExpand;

  const _DefinitionCard({
    required this.selection,
    required this.colors,
    required this.fontFamily,
    required this.canMovePrevious,
    required this.canMoveNext,
    this.onMovePrevious,
    this.onMoveNext,
    this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 320),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 34,
                          height: 4,
                          decoration: BoxDecoration(
                            color: colors.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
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
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Row(
                  children: [
                    _NavIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      enabled: canMovePrevious,
                      colors: colors,
                      onTap: onMovePrevious,
                    ),
                    const Spacer(),
                    _NavIconButton(
                      icon: Icons.arrow_forward_ios_rounded,
                      enabled: canMoveNext,
                      colors: colors,
                      onTap: onMoveNext,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavIconButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final AppColors colors;
  final VoidCallback? onTap;

  const _NavIconButton({
    required this.icon,
    required this.enabled,
    required this.colors,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: enabled ? onTap : null,
      icon: Icon(
        icon,
        size: 16,
        color: enabled ? colors.text : colors.verseNumber,
      ),
      splashRadius: 20,
    );
  }
}
