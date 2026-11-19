import 'package:material_ui/material_ui.dart';

import '../models/dictionary_entry.dart';
import '../theme/app_theme.dart';

Future<void> showDefinitionSheet(
  BuildContext context,
  DictionaryEntry entry,
  AppColors colors,
) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _DefinitionSheet(entry: entry, colors: colors),
  );
}

class _DefinitionSheet extends StatelessWidget {
  final DictionaryEntry entry;
  final AppColors colors;

  const _DefinitionSheet({required this.entry, required this.colors});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            // Chinese word
            Text(
              entry.term,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
            // Pinyin
            if (entry.reading.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                entry.reading,
                style: TextStyle(
                  fontSize: 15,
                  fontStyle: FontStyle.italic,
                  color: colors.muted,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Divider(height: 1, color: colors.divider),
            const SizedBox(height: 14),
            // Definitions
            ...entry.dictionaryGlosses.asMap().entries.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 20,
                      child: Text(
                        '${e.key + 1}.',
                        style: TextStyle(fontSize: 14, color: colors.muted),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        e.value,
                        style: TextStyle(
                          fontSize: 17,
                          color: colors.text,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
