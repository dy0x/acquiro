import 'package:material_ui/material_ui.dart';

import '../models/dictionary_entry.dart';
import '../theme/app_theme.dart';

class WordFrequencyView extends StatelessWidget {
  final DictionaryFrequency frequency;
  final AppColors colors;
  final bool compact;

  const WordFrequencyView({
    super.key,
    required this.frequency,
    required this.colors,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return compact
        ? _CompactFrequencyPill(frequency: frequency, colors: colors)
        : _ExpandedFrequencyCard(frequency: frequency, colors: colors);
  }
}

class _CompactFrequencyPill extends StatelessWidget {
  final DictionaryFrequency frequency;
  final AppColors colors;

  const _CompactFrequencyPill({required this.frequency, required this.colors});

  @override
  Widget build(BuildContext context) {
    final accent = _sourceColor(frequency, colors);
    final fill = Color.lerp(colors.surface, accent, 0.22) ?? colors.surface;
    final border = Color.lerp(colors.border, accent, 0.75) ?? colors.border;
    return SizedBox(
      height: 24,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border),
        ),
        child: Text(
          _rankLabel(frequency),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: accent,
            letterSpacing: 0.1,
          ),
        ),
      ),
    );
  }
}

class _ExpandedFrequencyCard extends StatelessWidget {
  final DictionaryFrequency frequency;
  final AppColors colors;

  const _ExpandedFrequencyCard({required this.frequency, required this.colors});

  @override
  Widget build(BuildContext context) {
    final accent = _sourceColor(frequency, colors);
    final edge = Color.lerp(colors.border, accent, 0.65) ?? colors.border;
    final fill = Color.lerp(colors.surface, accent, 0.12) ?? colors.surface;
    return SizedBox(
      height: 36,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: edge),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _sourceLabel(frequency),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              _rankLabel(frequency),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: accent,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _rankLabel(DictionaryFrequency frequency) {
  final rank = frequency.rank;
  if (rank != null) return '#$rank';
  return frequency.displayValue;
}

String _sourceLabel(DictionaryFrequency frequency) {
  final source = frequency.source.trim();
  final lower = source.toLowerCase();
  if (lower.contains('blcu')) return 'Daily Life';
  if (lower.contains('cuv')) return 'Bible';
  return source.isEmpty ? 'Frequency:' : source;
}

Color _sourceColor(DictionaryFrequency frequency, AppColors colors) {
  final lower = frequency.source.toLowerCase();
  if (lower.contains('blcu')) return colors.frequencyCorpus;
  if (lower.contains('cuv')) return colors.frequencyBible;
  return colors.muted;
}

/// One quiet line for the lookup panel, such as "Bible #558 · Daily life
/// #4,909".
String frequencyLine(List<DictionaryFrequency> frequencies) => frequencies
    .map((frequency) {
      final source = _sourceLabel(frequency);
      final rank = frequency.rank;
      final value = rank == null
          ? frequency.displayValue
          : '#${rank.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}';
      final label = source == 'Daily Life' ? 'Daily life' : source;
      return '$label $value';
    })
    .join(' · ');
