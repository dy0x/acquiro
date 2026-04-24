import 'package:flutter/material.dart';

import '../models/verse.dart';
import '../services/segmentation_service.dart';
import '../theme/app_theme.dart';
import 'tappable_chinese_text.dart';

class VerseWidget extends StatefulWidget {
  final Verse targetVerse;
  final Verse? nativeVerse;
  final List<Segment> segments;
  final bool tappable;
  final AppColors colors;
  final double fontSize;
  final String fontFamily;

  const VerseWidget({
    super.key,
    required this.targetVerse,
    this.nativeVerse,
    required this.segments,
    required this.tappable,
    required this.colors,
    required this.fontSize,
    required this.fontFamily,
  });

  @override
  State<VerseWidget> createState() => _VerseWidgetState();
}

class _VerseWidgetState extends State<VerseWidget>
    with SingleTickerProviderStateMixin {
  bool _showTranslation = false;

  late final AnimationController _ctrl;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        duration: const Duration(milliseconds: 220), vsync: this);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _showTranslation = !_showTranslation);
    _showTranslation ? _ctrl.forward() : _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final verse = widget.targetVerse;
    final native = widget.nativeVerse;
    final hasTranslation = native != null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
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
              const SizedBox(width: 14),
              Expanded(
                child: widget.tappable
                    ? TappableChineseText(
                        segments: widget.segments,
                        colors: colors,
                        fontSize: widget.fontSize,
                        fontFamily: widget.fontFamily,
                        onTap: hasTranslation ? _toggle : () {},
                      )
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: hasTranslation ? _toggle : null,
                        child: Text(
                          verse.text,
                          style: TextStyle(
                            fontSize: widget.fontSize,
                            height: 1.9,
                            color: colors.text,
                            letterSpacing: 0.1,
                            fontFamily: widget.fontFamily,
                          ),
                        ),
                      ),
              ),
            ],
          ),
          if (hasTranslation)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOut,
              child: _showTranslation
                  ? FadeTransition(
                      opacity: _fade,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 42, top: 2, bottom: 8),
                        child: Text(
                          native.text,
                          style: TextStyle(
                            fontSize: widget.fontSize * 0.76,
                            height: 1.6,
                            color: colors.muted,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }
}
