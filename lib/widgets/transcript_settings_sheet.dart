import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../data/transcript_translation_provider.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import 'native_menu_button.dart';

void showTranscriptSettingsSheet(
  BuildContext context, {
  String locale = 'zh-CN',
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => TranscriptSettingsSheet(locale: locale),
  );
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
  bool _preparing = false;
  String? _error;
  bool _checking = true;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _checkResources();
  }

  Future<void> _checkResources() async {
    try {
      final status = await ref
          .read(transcriptTranslationServiceProvider)
          .resourceStatus(widget.locale);
      if (!mounted) return;
      setState(() {
        _ready = status == 'ready';
        if (status == 'unavailable') {
          _error = 'Chinese–English translation is unavailable on this device.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Unable to check language resources. Try setup again.',
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _prepareTranslation() async {
    if (_preparing || _checking) return;
    setState(() {
      _preparing = true;
      _error = null;
    });
    try {
      await ref
          .read(transcriptTranslationServiceProvider)
          .prepare(widget.locale);
      if (!mounted) return;
      setState(() => _ready = true);
      ref.read(transcriptTranslationRevisionProvider.notifier).state++;
      ref.read(transcriptShowTranslationProvider.notifier).state = true;
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.code == 'cancelled'
              ? 'Setup cancelled. Try again when you are ready.'
              : 'Language setup failed. Check your connection and retry.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Translation setup is unavailable on this device.',
        );
      }
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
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
              _Toggle(label: 'Pinyin', provider: transcriptShowPinyinProvider),
              _Toggle(
                label: 'English translation',
                provider: transcriptShowTranslationProvider,
              ),
              ListTile(
                title: Text(
                  'Translation quality',
                  style: TextStyle(color: colors.text),
                ),
                subtitle: Text(
                  'Fluent uses Apple Intelligence on iOS 26.4+ when available; otherwise uses Fast.',
                  style: TextStyle(color: colors.muted),
                ),
                trailing: SizedBox(
                  // Fits "Fluent" and the chevron at any text size.
                  width: MediaQuery.textScalerOf(context).scale(64) + 56,
                  child: NativeMenuButton(
                    label: 'Translation quality',
                    selected: ref.watch(transcriptTranslationModeProvider),
                    items: const [
                      NativeMenuItem(TranscriptTranslationMode.fast, 'Fast'),
                      NativeMenuItem(
                        TranscriptTranslationMode.fluent,
                        'Fluent',
                      ),
                    ],
                    onSelected: (mode) =>
                        ref
                                .read(
                                  transcriptTranslationModeProvider.notifier,
                                )
                                .state =
                            mode,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'English translation runs on your iPhone. Download Chinese–English once before using it offline.',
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
                    _preparing
                        ? 'Preparing Chinese–English. Follow Apple’s download prompt if needed.'
                        : _checking
                        ? 'Checking language resources…'
                        : _error ??
                              (_ready
                                  ? 'Chinese–English ready offline.'
                                  : 'Chinese–English download required.'),
                    style: TextStyle(color: colors.muted),
                  ),
                ),
              ),
              if (!_ready || _error != null)
                TextButton(
                  onPressed: _preparing || _checking
                      ? null
                      : _prepareTranslation,
                  child: Text(
                    _preparing
                        ? 'Preparing / downloading…'
                        : _error != null
                        ? 'Retry setup'
                        : 'Download Chinese–English',
                  ),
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
    return SwitchListTile.adaptive(
      title: Text(label, style: TextStyle(color: colors.text)),
      value: ref.watch(provider),
      activeTrackColor: colors.accent,
      inactiveThumbColor: colors.muted,
      onChanged: (value) => ref.read(provider.notifier).state = value,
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
    return ListTile(
      title: Text(label, style: TextStyle(color: colors.text)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Decrease $label',
            icon: Icon(CupertinoIcons.minus, color: colors.text),
            onPressed: size <= 14
                ? null
                : () => ref.read(provider.notifier).state = size - 2,
          ),
          Text('${size.toInt()}', style: TextStyle(color: colors.text)),
          IconButton(
            tooltip: 'Increase $label',
            icon: Icon(CupertinoIcons.plus, color: colors.text),
            onPressed: size >= 32
                ? null
                : () => ref.read(provider.notifier).state = size + 2,
          ),
        ],
      ),
    );
  }
}
