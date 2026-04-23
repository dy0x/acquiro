import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app.dart' show themeModeProvider;
import '../data/preferences.dart';
import '../models/language.dart';
import '../theme/app_theme.dart';

void showSettingsSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _SettingsSheet(),
  );
}

class _SettingsSheet extends ConsumerWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final target = ref.watch(targetLanguageProvider);
    final native = ref.watch(nativeLanguageProvider);
    final themeMode = ref.watch(themeModeProvider);

    return Container(
      color: colors.surface,
      padding: EdgeInsets.only(
        top: 0,
        bottom: MediaQuery.of(context).padding.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 20),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          _SectionLabel(label: 'TARGET LANGUAGE', colors: colors),
          ...TargetLanguage.values.map((lang) => _LanguageOption(
                title: lang.displayName,
                subtitle: lang.subtitle,
                trailing: lang.nativeName,
                selected: lang == target,
                available: lang.available,
                colors: colors,
                onTap: lang.available
                    ? () => ref.read(targetLanguageProvider.notifier).state = lang
                    : null,
              )),
          const SizedBox(height: 8),
          _SectionLabel(label: 'NATIVE LANGUAGE', colors: colors),
          ...NativeLanguage.values.map((lang) => _LanguageOption(
                title: lang.displayName,
                subtitle: lang.subtitle,
                trailing: '',
                selected: lang == native,
                available: lang.available,
                colors: colors,
                onTap: lang.available
                    ? () => ref.read(nativeLanguageProvider.notifier).state = lang
                    : null,
              )),
          const SizedBox(height: 8),
          _SectionLabel(label: 'APPEARANCE', colors: colors),
          _AppearanceRow(colors: colors, themeMode: themeMode, ref: ref),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  final AppColors colors;

  const _SectionLabel({required this.label, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.2,
          color: colors.muted,
        ),
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final String trailing;
  final bool selected;
  final bool available;
  final AppColors colors;
  final VoidCallback? onTap;

  const _LanguageOption({
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.selected,
    required this.available,
    required this.colors,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = available ? colors.text : colors.muted;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? colors.text : colors.border,
                  width: selected ? 5 : 1.5,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(fontSize: 16, color: textColor, fontWeight: FontWeight.w400)),
                  Text(subtitle,
                      style: TextStyle(fontSize: 12, color: colors.muted)),
                ],
              ),
            ),
            if (trailing.isNotEmpty)
              Text(trailing,
                  style: TextStyle(fontSize: 14, color: colors.muted)),
          ],
        ),
      ),
    );
  }
}

class _AppearanceRow extends StatelessWidget {
  final AppColors colors;
  final ThemeMode themeMode;
  final WidgetRef ref;

  const _AppearanceRow(
      {required this.colors, required this.themeMode, required this.ref});

  @override
  Widget build(BuildContext context) {
    final isDark = themeMode == ThemeMode.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Icon(isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
              size: 20, color: colors.muted),
          const SizedBox(width: 14),
          Expanded(
            child: Text(isDark ? 'Dark' : 'Light',
                style: TextStyle(fontSize: 16, color: colors.text)),
          ),
          GestureDetector(
            onTap: () => ref.read(themeModeProvider.notifier).state =
                isDark ? ThemeMode.light : ThemeMode.dark,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 48,
              height: 28,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: isDark ? colors.text : colors.border,
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                alignment:
                    isDark ? Alignment.centerRight : Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? colors.background : Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(30),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        )
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
