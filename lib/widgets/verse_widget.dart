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

  const VerseWidget({
    super.key,
    required this.targetVerse,
    this.nativeVerse,
    required this.segments,
    required this.tappable,
    required this.colors,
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
      duration: const Duration(milliseconds: 220),
      vsync: this,
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toggleTranslation() {
    setState(() => _showTranslation = !_showTranslation);
    if (_showTranslation) {
      _ctrl.forward();
    } else {
      _ctrl.reverse();
    }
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
          // Target verse row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Verse number
              SizedBox(
                width: 28,
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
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
              // Target text
              Expanded(
                child: widget.tappable
                    ? TappableChineseText(
                        segments: widget.segments,
                        colors: colors,
                        onTap: hasTranslation ? _toggleTranslation : () {},
                      )
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: hasTranslation ? _toggleTranslation : null,
                        child: Text(
                          verse.text,
                          style: TextStyle(
                            fontSize: 18,
                            height: 1.9,
                            color: colors.text,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
              ),
            ],
          ),

          // Expandable native translation
          if (hasTranslation)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOut,
              child: _showTranslation
                  ? _TranslationView(
                      text: native.text,
                      fade: _fade,
                      colors: colors,
                    )
                  : const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }
}

class _TranslationView extends StatelessWidget {
  final String text;
  final Animation<double> fade;
  final AppColors colors;

  const _TranslationView({
    required this.text,
    required this.fade,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: fade,
      child: Padding(
        padding: const EdgeInsets.only(left: 42, top: 2, bottom: 8),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 15,
            height: 1.6,
            color: colors.muted,
            fontStyle: FontStyle.italic,
            letterSpacing: 0.1,
          ),
        ),
      ),
    );
  }
}
