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
          _SettingsSheet(scrollController: scrollController),
    ),
  );
}

class _SettingsSheet extends ConsumerWidget {
  final ScrollController scrollController;

  const _SettingsSheet({required this.scrollController});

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

    final availableTargetLanguages =
        [...TargetLanguage.values.where((lang) => lang.available)]
          ..sort((a, b) {
            final aExperimental = a.stage != LanguageStage.stable;
            final bExperimental = b.stage != LanguageStage.stable;
            if (aExperimental != bExperimental) return aExperimental ? 1 : -1;
            return a.displayName.compareTo(b.displayName);
          });
    final comingSoonTargetLanguages = [
      ...TargetLanguage.values.where((lang) => !lang.available),
    ]..sort((a, b) => a.displayName.compareTo(b.displayName));

    return Material(
      color: colors.surface,
      child: ListView(
        controller: scrollController,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom + 24,
        ),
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

          _SectionLabel(label: 'Appearance', colors: colors),
          _ThemePicker(current: themeMode, colors: colors, ref: ref),
          _SectionLabel(label: 'Text', colors: colors),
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
          _FontStyleRow(fontStyle: fontStyle, colors: colors, ref: ref),
          _SectionLabel(label: 'Reading', colors: colors),
          _ReadingModeRow(readingMode: readingMode, colors: colors, ref: ref),
          if (target == TargetLanguage.chineseCUV)
            SwitchListTile.adaptive(
              title: Text('Pinyin', style: TextStyle(color: colors.text)),
              subtitle: Text(
                'Show pronunciation above Chinese characters',
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
              activeTrackColor: colors.text,
              inactiveThumbColor: colors.muted,
              value: ref.watch(showPinyinProvider),
              onChanged: (value) =>
                  ref.read(showPinyinProvider.notifier).state = value,
            ),
          if (target == TargetLanguage.chineseCUV)
            SwitchListTile.adaptive(
              title: Text(
                'Tone colouring',
                style: TextStyle(color: colors.text),
              ),
              subtitle: Text(
                'Migaku: 1 red · 2 yellow · 3 green · 4 blue · 5 grey',
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
              activeTrackColor: colors.text,
              inactiveThumbColor: colors.muted,
              value: ref.watch(toneColoringProvider),
              onChanged: (value) =>
                  ref.read(toneColoringProvider.notifier).state = value,
            ),
          if (readingMode == ReadingMode.verse)
            _ParallelModeRow(
              parallelMode: parallelMode,
              colors: colors,
              ref: ref,
            ),
          if (readingMode == ReadingMode.verse && parallelMode)
            _BlurTranslationRow(
              blurTranslation: blurTranslation,
              colors: colors,
              ref: ref,
            ),

          const SizedBox(height: 8),
          ExpansionTile(
            maintainState: true,
            tilePadding: const EdgeInsets.symmetric(horizontal: 20),
            iconColor: colors.muted,
            collapsedIconColor: colors.muted,
            shape: const Border(),
            collapsedShape: const Border(),
            title: Text(
              'Languages & versions',
              style: TextStyle(color: colors.text),
            ),
            subtitle: Text(
              '${target.displayName} · ${native.displayName}',
              style: TextStyle(color: colors.muted),
            ),
            children: [
              const SizedBox(height: 8),
              _SectionLabel(label: 'TARGET LANGUAGE', colors: colors),
              ...availableTargetLanguages.map(
                (lang) => _LanguageOption(
                  title: lang.displayName,
                  subtitle: lang.subtitle,
                  trailing: lang.nativeName,
                  stage: lang.stage,
                  selected: lang == target,
                  available: lang.available,
                  colors: colors,
                  onTap: lang.available
                      ? () => ref.read(targetLanguageProvider.notifier).state =
                            lang
                      : null,
                ),
              ),
              ...comingSoonTargetLanguages.map(
                (lang) => _LanguageOption(
                  title: lang.displayName,
                  subtitle: lang.subtitle,
                  trailing: lang.nativeName,
                  stage: lang.stage,
                  selected: lang == target,
                  available: lang.available,
                  colors: colors,
                  onTap: lang.available
                      ? () => ref.read(targetLanguageProvider.notifier).state =
                            lang
                      : null,
                ),
              ),

              const SizedBox(height: 8),
              _SectionLabel(label: 'NATIVE LANGUAGE', colors: colors),
              ...NativeLanguage.values.map(
                (lang) => _LanguageOption(
                  title: lang.displayName,
                  subtitle: lang.subtitle,
                  trailing: '',
                  stage: LanguageStage.stable,
                  selected: lang == native,
                  available: lang.available,
                  colors: colors,
                  onTap: lang.available
                      ? () => ref.read(nativeLanguageProvider.notifier).state =
                            lang
                      : null,
                ),
              ),

              const SizedBox(height: 8),
              _SectionLabel(label: 'ENGLISH VERSIONS', colors: colors),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Keep at least one English version selected for translations and search.',
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
              ),
              const _EnglishVersionPicker(),
            ],
          ),
          Divider(indent: 20, endIndent: 20, color: colors.border, height: 24),
          ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 20),
            iconColor: colors.muted,
            collapsedIconColor: colors.muted,
            shape: const Border(),
            collapsedShape: const Border(),
            title: Text(
              'More reader options',
              style: TextStyle(fontSize: 14, color: colors.muted),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ControlRow(
                  label: Text(
                    'Words of Jesus',
                    style: TextStyle(fontSize: 14, color: colors.text),
                  ),
                  control: DropdownButton<WordsOfJesusMode>(
                    value: ref.watch(wordsOfJesusModeProvider),
                    dropdownColor: colors.surface,
                    style: TextStyle(fontSize: 14, color: colors.text),
                    underline: const SizedBox.shrink(),
                    items: WordsOfJesusMode.values
                        .map(
                          (mode) => DropdownMenuItem(
                            value: mode,
                            child: Text(switch (mode) {
                              WordsOfJesusMode.off => 'Off',
                              WordsOfJesusMode.red => 'Red',
                              WordsOfJesusMode.blue => 'Blue',
                            }),
                          ),
                        )
                        .toList(),
                    onChanged: (mode) {
                      if (mode != null) {
                        ref.read(wordsOfJesusModeProvider.notifier).state =
                            mode;
                      }
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  'Only available in annotated English text. Chinese text is not annotated.',
                  style: TextStyle(fontSize: 12, color: colors.muted),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: colors.muted,
                minimumSize: const Size(44, 44),
                textStyle: const TextStyle(fontSize: 12),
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
      (AppThemeMode.system, 'System'),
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
                          color: selected ? colors.text : colors.border,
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
                        color: selected ? colors.text : colors.muted,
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

class _FontStyleRow extends StatelessWidget {
  final ReaderFontStyle fontStyle;
  final AppColors colors;
  final WidgetRef ref;

  const _FontStyleRow({
    required this.fontStyle,
    required this.colors,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    final isSans = fontStyle == ReaderFontStyle.sans;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: _ControlRow(
        label: Text(
          'Font style',
          style: TextStyle(fontSize: 16, color: colors.text),
        ),
        control: _SegmentedToggle(
          left: 'Sans',
          right: 'Serif',
          leftFamily: 'NotoSansSC',
          rightFamily: 'NotoSerifSC',
          leftSelected: isSans,
          colors: colors,
          onTap: () => ref.read(fontStyleProvider.notifier).state = isSans
              ? ReaderFontStyle.serif
              : ReaderFontStyle.sans,
        ),
      ),
    );
  }
}

// ── Reading mode row ──────────────────────────────────────────────────────────

class _ReadingModeRow extends StatelessWidget {
  final ReadingMode readingMode;
  final AppColors colors;
  final WidgetRef ref;

  const _ReadingModeRow({
    required this.readingMode,
    required this.colors,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    final isVerse = readingMode == ReadingMode.verse;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: _ControlRow(
        label: Text(
          'Layout',
          style: TextStyle(fontSize: 16, color: colors.text),
        ),
        control: _SegmentedToggle(
          left: 'Verse',
          right: 'Paragraph',
          leftSelected: isVerse,
          colors: colors,
          onTap: () => ref.read(readingModeProvider.notifier).state = isVerse
              ? ReadingMode.paragraph
              : ReadingMode.verse,
        ),
      ),
    );
  }
}

// ── Parallel mode row ─────────────────────────────────────────────────────────

class _ParallelModeRow extends StatelessWidget {
  final bool parallelMode;
  final AppColors colors;
  final WidgetRef ref;

  const _ParallelModeRow({
    required this.parallelMode,
    required this.colors,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: _ControlRow(
        label: Text(
          'Show translation',
          style: TextStyle(fontSize: 16, color: colors.text),
        ),
        control: _SegmentedToggle(
          left: 'Off',
          right: 'On',
          leftSelected: !parallelMode,
          colors: colors,
          onTap: () =>
              ref.read(parallelModeProvider.notifier).state = !parallelMode,
        ),
      ),
    );
  }
}

class _BlurTranslationRow extends StatelessWidget {
  final bool blurTranslation;
  final AppColors colors;
  final WidgetRef ref;

  const _BlurTranslationRow({
    required this.blurTranslation,
    required this.colors,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: _ControlRow(
        label: Text(
          'Blur translation',
          style: TextStyle(fontSize: 16, color: colors.text),
        ),
        control: _SegmentedToggle(
          left: 'Off',
          right: 'On',
          leftSelected: !blurTranslation,
          colors: colors,
          onTap: () => ref.read(blurTranslationProvider.notifier).state =
              !blurTranslation,
        ),
      ),
    );
  }
}

// ── Shared segmented toggle ───────────────────────────────────────────────────

class _SegmentedToggle extends StatelessWidget {
  final String left;
  final String right;
  final String? leftFamily;
  final String? rightFamily;
  final bool leftSelected;
  final AppColors colors;
  final VoidCallback onTap;

  const _SegmentedToggle({
    required this.left,
    required this.right,
    this.leftFamily,
    this.rightFamily,
    required this.leftSelected,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      value: leftSelected ? left : right,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.border, width: 0.5),
            color: colors.background,
          ),
          child: Wrap(
            children: [
              _Segment(
                label: left,
                selected: leftSelected,
                family: leftFamily,
                colors: colors,
                isLeft: true,
              ),
              _Segment(
                label: right,
                selected: !leftSelected,
                family: rightFamily,
                colors: colors,
                isLeft: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  final String label;
  final bool selected;
  final String? family;
  final AppColors colors;
  final bool isLeft;

  const _Segment({
    required this.label,
    required this.selected,
    this.family,
    required this.colors,
    required this.isLeft,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: selected ? colors.text : Colors.transparent,
        borderRadius: BorderRadius.horizontal(
          left: isLeft ? const Radius.circular(7) : Radius.zero,
          right: !isLeft ? const Radius.circular(7) : Radius.zero,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontFamily: family,
          fontWeight: FontWeight.w500,
          color: selected ? colors.background : colors.muted,
        ),
      ),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────────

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
          fontSize: 11,
          fontWeight: FontWeight.w600,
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
