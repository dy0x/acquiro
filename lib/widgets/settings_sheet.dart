import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import 'reader_guidance.dart';
import '../models/language.dart';
import '../theme/app_theme.dart';

void showSettingsSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.92,
      expand: false,
      snap: true,
      snapSizes: const [0.6, 0.92],
      builder: (context, scrollController) =>
          _SettingsPages(scrollController: scrollController),
    ),
  );
}

/// Settings and its Languages page share one sheet, like a navigation
/// stack inside an iOS sheet.
class _SettingsPages extends StatefulWidget {
  final ScrollController scrollController;

  const _SettingsPages({required this.scrollController});

  @override
  State<_SettingsPages> createState() => _SettingsPagesState();
}

class _SettingsPagesState extends State<_SettingsPages> {
  bool _languages = false;

  void _show(bool languages) {
    setState(() => _languages = languages);
    if (widget.scrollController.hasClients) {
      widget.scrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: Duration(milliseconds: reduceMotion ? 0 : 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final entering = child.key == ValueKey(_languages);
        final from = Offset(_languages == entering ? 0.25 : -0.25, 0);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(begin: from, end: Offset.zero).animate(animation),
            child: child,
          ),
        );
      },
      child: _languages
          ? _LanguagesPage(
              key: const ValueKey(true),
              scrollController: widget.scrollController,
              onBack: () => _show(false),
            )
          : _SettingsSheet(
              key: const ValueKey(false),
              scrollController: widget.scrollController,
              onOpenLanguages: () => _show(true),
            ),
    );
  }
}

class _SettingsSheet extends ConsumerWidget {
  final ScrollController scrollController;
  final VoidCallback onOpenLanguages;

  const _SettingsSheet({
    super.key,
    required this.scrollController,
    required this.onOpenLanguages,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final target = ref.watch(targetLanguageProvider);
    final native = ref.watch(nativeLanguageProvider);
    final themeMode = ref.watch(appThemeModeProvider);
    final fontSize = ref.watch(fontSizeProvider);
    final englishFontSize = ref.watch(englishFontSizeProvider);
    final fontStyle = ref.watch(fontStyleProvider);
    final readingMode = ref.watch(readingModeProvider);
    final parallelMode = ref.watch(parallelModeProvider);
    final blurTranslation = ref.watch(blurTranslationProvider);

    final wordsOfJesus = ref.watch(wordsOfJesusModeProvider);

    return Material(
      color: colors.surface,
      child: ListView(
        controller: scrollController,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom + 24,
        ),
        children: [
          _SheetHandle(colors: colors),
          _NavigationRow(
            title: 'Languages & versions',
            subtitle: '${target.displayName} · ${native.displayName}',
            colors: colors,
            onTap: onOpenLanguages,
          ),
          _SectionLabel(label: 'APPEARANCE', colors: colors),
          _ThemePicker(current: themeMode, colors: colors, ref: ref),
          _SectionLabel(label: 'ACCENT', colors: colors),
          _AccentPicker(colors: colors),
          _SectionLabel(label: 'TEXT', colors: colors),
          _FontSizeRow(
            label: '${target.displayName} font size',
            fontSize: fontSize,
            colors: colors,
            onChanged: (value) =>
                ref.read(fontSizeProvider.notifier).state = value,
          ),
          _FontSizeRow(
            label: 'English font size',
            fontSize: englishFontSize,
            colors: colors,
            onChanged: (value) =>
                ref.read(englishFontSizeProvider.notifier).state = value,
          ),
          _ChoiceRow<ReaderFontStyle>(
            label: 'Font style',
            value: fontStyle,
            colors: colors,
            options: const {
              ReaderFontStyle.sans: ('Sans', 'NotoSansSC'),
              ReaderFontStyle.serif: ('Serif', 'NotoSerifSC'),
            },
            onChanged: (value) =>
                ref.read(fontStyleProvider.notifier).state = value,
          ),
          _SectionLabel(label: 'READING', colors: colors),
          _ChoiceRow<ReadingMode>(
            label: 'Layout',
            value: readingMode,
            colors: colors,
            options: const {
              ReadingMode.verse: ('Verse', null),
              ReadingMode.paragraph: ('Paragraph', null),
            },
            onChanged: (value) =>
                ref.read(readingModeProvider.notifier).state = value,
          ),
          if (readingMode == ReadingMode.verse)
            _SwitchRow(
              title: 'Show English',
              subtitle: 'Under every verse. EN in the reader does the same.',
              value: parallelMode,
              colors: colors,
              onChanged: (value) =>
                  ref.read(parallelModeProvider.notifier).state = value,
            ),
          if (readingMode == ReadingMode.verse && parallelMode)
            _SwitchRow(
              title: 'Blur English until tapped',
              subtitle: 'Read first, then check yourself.',
              value: blurTranslation,
              colors: colors,
              onChanged: (value) =>
                  ref.read(blurTranslationProvider.notifier).state = value,
            ),
          if (target == TargetLanguage.chineseCUV) ...[
            _SwitchRow(
              title: 'Pinyin',
              subtitle: 'Show pronunciation above Chinese characters',
              value: ref.watch(showPinyinProvider),
              colors: colors,
              onChanged: (value) =>
                  ref.read(showPinyinProvider.notifier).state = value,
            ),
            _SwitchRow(
              title: 'Tone colouring',
              subtitleWidget: _ToneSwatches(colors: colors),
              value: ref.watch(toneColoringProvider),
              colors: colors,
              onChanged: (value) =>
                  ref.read(toneColoringProvider.notifier).state = value,
            ),
          ],
          _ChoiceRow<WordsOfJesusMode>(
            label: 'Words of Jesus',
            value: wordsOfJesus,
            colors: colors,
            options: const {
              WordsOfJesusMode.off: ('Off', null),
              WordsOfJesusMode.red: ('Red', null),
              WordsOfJesusMode.blue: ('Blue', null),
            },
            onChanged: (value) =>
                ref.read(wordsOfJesusModeProvider.notifier).state = value,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Colours the words of Jesus in English. Chinese text is not '
              'annotated.',
              style: TextStyle(fontSize: 13, color: colors.muted),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: colors.muted,
                minimumSize: const Size(44, 44),
                textStyle: const TextStyle(fontSize: 13),
              ),
              icon: const Icon(CupertinoIcons.question_circle, size: 16),
              label: const Text('How to read'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  backgroundColor: colors.surface,
                  title: Text(
                    'How to read',
                    style: TextStyle(color: colors.text),
                  ),
                  content: const SingleChildScrollView(child: ReaderGuidance()),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text('Done', style: TextStyle(color: colors.text)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguagesPage extends ConsumerWidget {
  final ScrollController scrollController;
  final VoidCallback onBack;

  const _LanguagesPage({
    super.key,
    required this.scrollController,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final target = ref.watch(targetLanguageProvider);
    final native = ref.watch(nativeLanguageProvider);
    final targetLanguages = [...TargetLanguage.values]
      ..sort((a, b) {
        int rank(TargetLanguage lang) => !lang.available
            ? 2
            : lang.stage != LanguageStage.stable
            ? 1
            : 0;
        final byRank = rank(a).compareTo(rank(b));
        return byRank != 0 ? byRank : a.displayName.compareTo(b.displayName);
      });

    return Material(
      color: colors.surface,
      child: ListView(
        controller: scrollController,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom + 24,
        ),
        children: [
          _SheetHandle(colors: colors),
          Row(
            children: [
              const SizedBox(width: 4),
              TextButton.icon(
                onPressed: onBack,
                style: TextButton.styleFrom(
                  foregroundColor: colors.text,
                  minimumSize: const Size(44, 44),
                ),
                icon: const Icon(CupertinoIcons.chevron_back, size: 20),
                label: const Text('Settings', style: TextStyle(fontSize: 16)),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text(
              'Languages & versions',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
          ),
          _SectionLabel(label: 'TARGET LANGUAGE', colors: colors),
          for (final lang in targetLanguages)
            _LanguageOption(
              title: lang.displayName,
              subtitle: lang.subtitle,
              trailing: lang.nativeName,
              stage: lang.stage,
              selected: lang == target,
              available: lang.available,
              colors: colors,
              onTap: lang.available
                  ? () => ref.read(targetLanguageProvider.notifier).state = lang
                  : null,
            ),
          _SectionLabel(label: 'NATIVE LANGUAGE', colors: colors),
          for (final lang in NativeLanguage.values)
            _LanguageOption(
              title: lang.displayName,
              subtitle: lang.subtitle,
              trailing: '',
              stage: LanguageStage.stable,
              selected: lang == native,
              available: lang.available,
              colors: colors,
              onTap: lang.available
                  ? () => ref.read(nativeLanguageProvider.notifier).state = lang
                  : null,
            ),
          _SectionLabel(label: 'ENGLISH VERSIONS', colors: colors),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Keep at least one English version selected for translations '
              'and search. Drag to set the order.',
              style: TextStyle(color: colors.muted, fontSize: 13),
            ),
          ),
          const _EnglishVersionPicker(),
        ],
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  final AppColors colors;

  const _SheetHandle({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 12),
        child: Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: colors.border,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

class _NavigationRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final AppColors colors;
  final VoidCallback onTap;

  const _NavigationRow({
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      minTileHeight: 56,
      title: Text(title, style: TextStyle(fontSize: 16, color: colors.text)),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 13, color: colors.muted),
      ),
      trailing: Icon(
        CupertinoIcons.chevron_right,
        size: 18,
        color: colors.verseNumber,
      ),
      onTap: onTap,
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final bool value;
  final AppColors colors;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    required this.value,
    required this.colors,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(title, style: TextStyle(fontSize: 16, color: colors.text)),
      subtitle:
          subtitleWidget ??
          (subtitle == null
              ? null
              : Text(
                  subtitle!,
                  style: TextStyle(color: colors.muted, fontSize: 13),
                )),
      activeTrackColor: colors.accent,
      inactiveThumbColor: colors.muted,
      value: value,
      onChanged: onChanged,
    );
  }
}

class _ToneSwatches extends StatelessWidget {
  final AppColors colors;

  const _ToneSwatches({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Tone 1 red, 2 yellow, 3 green, 4 blue, neutral grey',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 10,
          runSpacing: 4,
          children: [
            for (final (tone, sample) in const [
              (1, 'mā'),
              (2, 'má'),
              (3, 'mǎ'),
              (4, 'mà'),
              (5, 'ma'),
            ])
              Text(
                sample,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.toneColor(tone),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceRow<T extends Object> extends StatelessWidget {
  final String label;
  final T value;
  final Map<T, (String, String?)> options;
  final AppColors colors;
  final ValueChanged<T> onChanged;

  const _ChoiceRow({
    required this.label,
    required this.value,
    required this.options,
    required this.colors,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: _ControlRow(
        label: Text(label, style: TextStyle(fontSize: 16, color: colors.text)),
        control: CupertinoSlidingSegmentedControl<T>(
          groupValue: value,
          backgroundColor: colors.divider,
          thumbColor: colors.background,
          children: {
            for (final entry in options.entries)
              entry.key: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Text(
                  entry.value.$1,
                  style: TextStyle(
                    fontSize: 14,
                    fontFamily: entry.value.$2,
                    fontWeight: entry.key == value
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: colors.text,
                  ),
                ),
              ),
          },
          onValueChanged: (selected) {
            if (selected != null) onChanged(selected);
          },
        ),
      ),
    );
  }
}

class _EnglishVersionPicker extends ConsumerStatefulWidget {
  const _EnglishVersionPicker();

  @override
  ConsumerState<_EnglishVersionPicker> createState() =>
      _EnglishVersionPickerState();
}

class _EnglishVersionPickerState extends ConsumerState<_EnglishVersionPicker> {
  late final List<EnglishBibleVersion> _versions;

  @override
  void initState() {
    super.initState();
    _versions = [...ref.read(englishBibleVersionOrderProvider)];
  }

  void _saveSelection(Set<EnglishBibleVersion> selected) {
    ref.read(englishBibleVersionsProvider.notifier).state = _versions
        .where(selected.contains)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final selected = ref.watch(englishBibleVersionsProvider);
    return ReorderableListView.builder(
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: _versions.length,
      onReorderItem: (oldIndex, newIndex) {
        setState(() {
          final version = _versions.removeAt(oldIndex);
          _versions.insert(newIndex, version);
        });
        ref.read(englishBibleVersionOrderProvider.notifier).state = [
          ..._versions,
        ];
        _saveSelection(selected.toSet());
      },
      itemBuilder: (context, index) {
        final version = _versions[index];
        final checked = selected.contains(version);
        void toggle() {
          if (checked && selected.length == 1) return;
          final updated = selected.toSet();
          checked ? updated.remove(version) : updated.add(version);
          _saveSelection(updated);
        }

        return ListTile(
          key: ValueKey(version),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          onTap: toggle,
          leading: Checkbox(
            value: checked,
            onChanged: (_) => toggle(),
            activeColor: colors.text,
            checkColor: colors.background,
            side: BorderSide(color: colors.border),
          ),
          title: Text(
            version.displayName,
            style: TextStyle(color: colors.text),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Semantics(
                  label: 'Reorder ${version.displayName}',
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(
                      CupertinoIcons.line_horizontal_3,
                      color: colors.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Theme picker ──────────────────────────────────────────────────────────────

class _AccentPicker extends ConsumerWidget {
  final AppColors colors;

  const _AccentPicker({required this.colors});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appAccentProvider);
    final mode = Theme.of(context).brightness == Brightness.dark
        ? AppThemeMode.dark
        : ref.watch(appThemeModeProvider) == AppThemeMode.sepia
        ? AppThemeMode.sepia
        : AppThemeMode.light;
    const names = {
      AppAccent.ink: 'Ink',
      AppAccent.plum: 'Plum',
      AppAccent.teal: 'Teal',
      AppAccent.umber: 'Umber',
      AppAccent.slate: 'Slate',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final accent in AppAccent.values)
                Semantics(
                  button: true,
                  selected: accent == current,
                  label: '${names[accent]} accent',
                  excludeSemantics: true,
                  onTap: () =>
                      ref.read(appAccentProvider.notifier).state = accent,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        ref.read(appAccentProvider.notifier).state = accent,
                    child: SizedBox(
                      width:
                          52 * MediaQuery.textScalerOf(context).scale(10) / 10,
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 44,
                            height: 44,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: accent == current
                                    ? colors.accent
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.accentFor(accent, mode),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            names[accent]!,
                            style: TextStyle(
                              fontSize: 11,
                              color: accent == current
                                  ? colors.text
                                  : colors.muted,
                              fontWeight: accent == current
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Colours the passage title, EN, selected words and active '
            'controls.',
            style: TextStyle(fontSize: 13, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _ThemePicker extends StatelessWidget {
  final AppThemeMode current;
  final AppColors colors;
  final WidgetRef ref;

  const _ThemePicker({
    required this.current,
    required this.colors,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    const options = [
      (AppThemeMode.system, 'Auto'),
      (AppThemeMode.light, 'Light'),
      (AppThemeMode.sepia, 'Sepia'),
      (AppThemeMode.dark, 'Dark'),
      (AppThemeMode.amoled, 'AMOLED'),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: options.map((opt) {
          final (mode, label) = opt;
          final selected = current == mode;
          return SizedBox(
            width: 54 * MediaQuery.textScalerOf(context).scale(10) / 10,
            child: Semantics(
              button: true,
              selected: selected,
              label: label,
              onTap: () => ref.read(appThemeModeProvider.notifier).state = mode,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    ref.read(appThemeModeProvider.notifier).state = mode,
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected ? colors.accent : colors.border,
                          width: selected ? 2.5 : 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(20),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: ClipOval(child: _ThemeCircleContent(mode: mode)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 10,
                        color: selected ? colors.accent : colors.muted,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ThemeCircleContent extends StatelessWidget {
  final AppThemeMode mode;
  const _ThemeCircleContent({required this.mode});

  @override
  Widget build(BuildContext context) {
    if (mode == AppThemeMode.system) {
      // Half light / half dark
      return Row(
        children: [
          Expanded(
            child: Container(
              color: const Color(0xFFFFFFFF),
              child: const Center(
                child: Text(
                  'A',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1C1C1E),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Container(
              color: const Color(0xFF0E0E10),
              child: const Center(
                child: Text(
                  'A',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFECECF0),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    const palette = {
      AppThemeMode.light: (Color(0xFFFFFFFF), Color(0xFF1C1C1E)),
      AppThemeMode.sepia: (Color(0xFFF5EDD6), Color(0xFF2C1A0E)),
      AppThemeMode.dark: (Color(0xFF0E0E10), Color(0xFFECECF0)),
      AppThemeMode.amoled: (Color(0xFF000000), Color(0xFFECECF0)),
    };
    final (bg, fg) = palette[mode]!;
    return Container(
      color: bg,
      child: Center(
        child: Text(
          'A',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: fg,
            fontFamily: 'NotoSansSC',
          ),
        ),
      ),
    );
  }
}

// ── Font size row ─────────────────────────────────────────────────────────────

class _FontSizeRow extends StatelessWidget {
  final double fontSize;
  final AppColors colors;
  final String label;
  final ValueChanged<double> onChanged;

  const _FontSizeRow({
    required this.fontSize,
    required this.colors,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: _ControlRow(
        label: Text(label, style: TextStyle(fontSize: 16, color: colors.text)),
        control: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StepBtn(
              icon: CupertinoIcons.minus,
              label: 'Decrease $label',
              enabled: fontSize > 14,
              colors: colors,
              onTap: () => onChanged(fontSize - 2),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 44,
              child: Text(
                '${fontSize.toInt()}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: colors.text,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 12),
            _StepBtn(
              icon: CupertinoIcons.plus,
              label: 'Increase $label',
              enabled: fontSize < 32,
              colors: colors,
              onTap: () => onChanged(fontSize + 2),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;
  final AppColors colors;
  final VoidCallback onTap;

  const _StepBtn({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.border, width: 0.5),
                color: colors.background,
              ),
              child: Icon(
                icon,
                size: 16,
                color: enabled ? colors.text : colors.verseNumber,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Font style row ────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  final AppColors colors;

  const _SectionLabel({required this.label, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 6),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
          color: colors.muted,
        ),
      ),
    );
  }
}

// ── Language option ───────────────────────────────────────────────────────────

class _LanguageOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final String trailing;
  final LanguageStage stage;
  final bool selected;
  final bool available;
  final AppColors colors;
  final VoidCallback? onTap;

  const _LanguageOption({
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.stage,
    required this.selected,
    required this.available,
    required this.colors,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = colors.text;
    final subtitleColor = available ? colors.muted : colors.verseNumber;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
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
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          color: textColor,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      if (stage != LanguageStage.stable) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.muted.withAlpha(30),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: colors.muted.withAlpha(60),
                              width: 0.5,
                            ),
                          ),
                          child: Text(
                            stage.name,
                            style: TextStyle(
                              fontSize: 10,
                              color: colors.muted,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: subtitleColor),
                  ),
                ],
              ),
            ),
            if (trailing.isNotEmpty)
              Text(
                trailing,
                style: TextStyle(fontSize: 14, color: colors.muted),
              ),
          ],
        ),
      ),
    );
  }
}

// Stack controls when larger accessibility text needs more horizontal space.
class _ControlRow extends StatelessWidget {
  final Widget label;
  final Widget control;

  const _ControlRow({required this.label, required this.control});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(16) > 20) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [label, const SizedBox(height: 6), control],
      );
    }
    return Row(
      children: [
        Expanded(child: label),
        const SizedBox(width: 12),
        control,
      ],
    );
  }
}
