import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import 'package:flutter/services.dart';

import '../data/preferences.dart';
import '../data/transcript_translation_provider.dart';
import '../services/native_form_sheet.dart';
import '../services/native_list_sheet.dart';
import '../theme/app_theme.dart';
import 'native_menu_button.dart';
import 'platform_skin.dart';

const _fluentNote =
    'Fluent uses Apple Intelligence on iOS 26.4+ when available; otherwise uses Fast.';
const _offlineNote =
    'English translation runs on your iPhone. Download Chinese–English once before using it offline.';
const _minSize = 14;
const _maxSize = 32;

/// Shows transcript settings: a SwiftUI form on iOS, this Flutter sheet
/// elsewhere or if iOS cannot present the form.
Future<void> showTranscriptSettingsSheet(
  BuildContext context, {
  String locale = 'zh-CN',
}) async {
  if (useNativeSheets) {
    final result = await _showNativeTranscriptSettings(context, locale);
    if (result is! NativeFormFailed || result.code == 'busy') return;
    if (!context.mounted) return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => TranscriptSettingsSheet(locale: locale),
  );
}

/// Whether Chinese–English translation is ready offline, and preparing it.
/// Shared by the Flutter sheet and the native form.
class TranscriptReadiness extends ChangeNotifier {
  final TranscriptTranslationService service;
  final String locale;

  /// Runs after a successful [prepare], unless this has been disposed.
  final VoidCallback onPrepared;

  TranscriptReadiness({
    required this.service,
    required this.locale,
    required this.onPrepared,
  });

  bool checking = true;
  bool preparing = false;
  bool ready = false;
  String? error;
  bool _disposed = false;

  void _set(VoidCallback change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  Future<void> check() async {
    try {
      final status = await service.resourceStatus(locale);
      _set(() {
        ready = status == 'ready';
        if (status == 'unavailable') {
          error = 'Chinese–English translation is unavailable on this device.';
        }
      });
    } catch (_) {
      _set(
        () => error = 'Unable to check language resources. Try setup again.',
      );
    } finally {
      _set(() => checking = false);
    }
  }

  Future<void> prepare() async {
    if (preparing || checking) return;
    _set(() {
      preparing = true;
      error = null;
    });
    try {
      await service.prepare(locale);
      if (_disposed) return;
      _set(() => ready = true);
      onPrepared();
    } on PlatformException catch (e) {
      _set(
        () => error = e.code == 'cancelled'
            ? 'Setup cancelled. Try again when you are ready.'
            : 'Language setup failed. Check your connection and retry.',
      );
    } catch (_) {
      _set(() => error = 'Translation setup is unavailable on this device.');
    } finally {
      _set(() => preparing = false);
    }
  }

  String get message => preparing
      ? 'Preparing Chinese–English. Follow Apple’s download prompt if needed.'
      : checking
      ? 'Checking language resources…'
      : error ??
            (ready
                ? 'Chinese–English ready offline.'
                : 'Chinese–English download required.');

  /// The setup button's label, or null when no button is needed.
  String? get actionTitle => ready && error == null
      ? null
      : preparing
      ? 'Preparing / downloading…'
      : error != null
      ? 'Retry setup'
      : 'Download Chinese–English';

  bool get canPrepare => !preparing && !checking;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

TranscriptReadiness _readiness(ProviderContainer container, String locale) =>
    TranscriptReadiness(
      service: container.read(transcriptTranslationServiceProvider),
      locale: locale,
      onPrepared: () {
        container.read(transcriptTranslationRevisionProvider.notifier).state++;
        container.read(transcriptShowTranslationProvider.notifier).state = true;
      },
    );

// Row ids for the native form.
const _zhSize = 'zhSize';
const _enSize = 'enSize';
const _mode = 'mode';
const _status = 'status';
final _toggles = {
  'tone': transcriptToneColoringProvider,
  'pinyin': transcriptShowPinyinProvider,
  'translation': transcriptShowTranslationProvider,
};

Future<NativeFormResult> _showNativeTranscriptSettings(
  BuildContext context,
  String locale,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final readiness = _readiness(container, locale);

  NativeFormStepper size(String id, String title, StateProvider<double> p) =>
      NativeFormStepper(
        id: id,
        title: title,
        symbol: 'textformat.size',
        value: container.read(p).round().clamp(_minSize, _maxSize),
        min: _minSize,
        max: _maxSize,
        step: 2,
      );
  NativeFormToggle toggle(String id, String title, String symbol) =>
      NativeFormToggle(
        id: id,
        title: title,
        symbol: symbol,
        value: container.read(_toggles[id]!),
      );
  List<NativeFormSection> sections() => [
    NativeFormSection(
      header: 'Text',
      rows: [
        size(_zhSize, 'Chinese font size', transcriptFontSizeProvider),
        size(_enSize, 'English font size', transcriptEnglishFontSizeProvider),
        toggle('tone', 'Tone colouring', 'paintpalette'),
        toggle('pinyin', 'Pinyin', 'textformat.alt'),
        toggle('translation', 'English translation', 'character.bubble'),
        NativeFormMenu(
          id: _mode,
          title: 'Translation quality',
          subtitle: _fluentNote,
          symbol: 'globe',
          options: [
            for (final mode in TranscriptTranslationMode.values)
              NativeFormOption(mode.name, switch (mode) {
                .fast => 'Fast',
                .fluent => 'Fluent',
              }),
          ],
          selected: container.read(transcriptTranslationModeProvider).name,
        ),
      ],
    ),
    NativeFormSection(
      header: 'Translation',
      footer: _offlineNote,
      rows: [
        NativeFormStatus(
          id: _status,
          title: readiness.message,
          busy: readiness.checking || readiness.preparing,
          error: readiness.error != null,
          actionTitle: readiness.actionTitle,
        ),
      ],
    ),
  ];

  void push() => unawaited(NativeFormSheet.update(sections()));
  void set<T>(StateProvider<T> provider, T value) =>
      container.read(provider.notifier).state = value;

  readiness.addListener(push);
  final subscriptions = [
    for (final provider in <ProviderListenable<Object>>[
      transcriptFontSizeProvider,
      transcriptEnglishFontSizeProvider,
      transcriptTranslationModeProvider,
      ..._toggles.values,
    ])
      container.listen(provider, (_, _) => push()),
  ];
  unawaited(readiness.check());
  try {
    return await NativeFormSheet.show(
      context,
      title: 'Transcript settings',
      sections: sections(),
      onEvent: (event) => switch (event) {
        NativeFormChanged(id: _zhSize, value: final int v) => set(
          transcriptFontSizeProvider,
          v.clamp(_minSize, _maxSize).toDouble(),
        ),
        NativeFormChanged(id: _enSize, value: final int v) => set(
          transcriptEnglishFontSizeProvider,
          v.clamp(_minSize, _maxSize).toDouble(),
        ),
        NativeFormChanged(id: _mode, value: final String v) =>
          TranscriptTranslationMode.values
              .where((mode) => mode.name == v)
              .forEach((mode) => set(transcriptTranslationModeProvider, mode)),
        NativeFormChanged(:final id, value: final bool v)
            when _toggles.containsKey(id) =>
          set(_toggles[id]!, v),
        NativeFormAction(id: _status) when readiness.canPrepare => unawaited(
          readiness.prepare(),
        ),
        _ => null,
      },
    );
  } finally {
    for (final subscription in subscriptions) {
      subscription.close();
    }
    readiness.dispose();
  }
}

class TranscriptSettingsSheet extends ConsumerStatefulWidget {
  final String locale;
  const TranscriptSettingsSheet({super.key, this.locale = 'zh-CN'});

  @override
  ConsumerState<TranscriptSettingsSheet> createState() =>
      _TranscriptSettingsSheetState();
}

class _TranscriptSettingsSheetState
    extends ConsumerState<TranscriptSettingsSheet> {
  late final _status = _readiness(
    ProviderScope.containerOf(context, listen: false),
    widget.locale,
  )..addListener(_changed);

  void _changed() => setState(() {});

  @override
  void initState() {
    super.initState();
    _status.check();
  }

  @override
  void dispose() {
    _status.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Material(
      color: colors.surface,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Transcript settings',
                style: TextStyle(fontSize: 20, color: colors.text),
              ),
              const SizedBox(height: 16),
              SkinGroup(
                label: 'TEXT',
                onSheet: true,
                children: [
                  _SizeControl(
                    label: 'Chinese font size',
                    provider: transcriptFontSizeProvider,
                  ),
                  _SizeControl(
                    label: 'English font size',
                    provider: transcriptEnglishFontSizeProvider,
                  ),
                  _Toggle(
                    label: 'Tone colouring',
                    provider: transcriptToneColoringProvider,
                  ),
                  _Toggle(
                    label: 'Pinyin',
                    provider: transcriptShowPinyinProvider,
                  ),
                  _Toggle(
                    label: 'English translation',
                    provider: transcriptShowTranslationProvider,
                  ),
                  SkinTile(
                    icon: CupertinoIcons.globe,
                    label: 'Translation quality',
                    subtitle: _fluentNote,
                    trailing: SizedBox(
                      // Fits "Fluent" and the chevron at any text size.
                      width: MediaQuery.textScalerOf(context).scale(64) + 56,
                      child: NativeMenuButton(
                        label: 'Translation quality',
                        selected: ref.watch(transcriptTranslationModeProvider),
                        items: const [
                          NativeMenuItem(
                            TranscriptTranslationMode.fast,
                            'Fast',
                          ),
                          NativeMenuItem(
                            TranscriptTranslationMode.fluent,
                            'Fluent',
                          ),
                        ],
                        onSelected: (mode) =>
                            ref
                                    .read(
                                      transcriptTranslationModeProvider
                                          .notifier,
                                    )
                                    .state =
                                mode,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  _offlineNote,
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
              ),
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Text(
                    _status.message,
                    style: TextStyle(color: colors.muted),
                  ),
                ),
              ),
              if (_status.actionTitle case final title?)
                SkinButton(
                  style: SkinButtonStyle.plain,
                  onPressed: _status.canPrepare ? _status.prepare : null,
                  child: Text(title),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Toggle extends ConsumerWidget {
  final String label;
  final StateProvider<bool> provider;
  const _Toggle({required this.label, required this.provider});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final value = ref.watch(provider);
    void change(bool value) => ref.read(provider.notifier).state = value;
    return SkinTile(
      icon: CupertinoIcons.textformat,
      label: label,
      onTap: () => change(!value),
      trailing: SizedBox(
        height: 44,
        child: Switch.adaptive(
          value: value,
          activeTrackColor: colors.accent,
          inactiveThumbColor: colors.muted,
          onChanged: change,
        ),
      ),
    );
  }
}

class _SizeControl extends ConsumerWidget {
  final String label;
  final StateProvider<double> provider;
  const _SizeControl({required this.label, required this.provider});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final size = ref.watch(provider);
    return SkinTile(
      icon: CupertinoIcons.textformat_size,
      label: label,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SkinIconButton(
            icon: CupertinoIcons.minus,
            size: 24,
            color: colors.text,
            tooltip: 'Decrease $label',
            onPressed: size <= _minSize
                ? null
                : () => ref.read(provider.notifier).state = size - 2,
          ),
          Text('${size.toInt()}', style: TextStyle(color: colors.text)),
          SkinIconButton(
            icon: CupertinoIcons.plus,
            size: 24,
            color: colors.text,
            tooltip: 'Increase $label',
            onPressed: size >= _maxSize
                ? null
                : () => ref.read(provider.notifier).state = size + 2,
          ),
        ],
      ),
    );
  }
}
