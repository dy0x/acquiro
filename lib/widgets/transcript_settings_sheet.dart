import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../data/transcript_translation_provider.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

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

  Future<void> _prepareTranslation() async {
    setState(() {
      _preparing = true;
      _error = null;
    });
    try {
      await ref
          .read(transcriptTranslationServiceProvider)
          .prepare(widget.locale);
      if (!mounted) return;
      ref.read(transcriptTranslationRevisionProvider.notifier).state++;
      ref.read(transcriptShowTranslationProvider.notifier).state = true;
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message);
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
                trailing: DropdownButton<TranscriptTranslationMode>(
                  value: ref.watch(transcriptTranslationModeProvider),
                  dropdownColor: colors.surface,
                  style: TextStyle(color: colors.text),
                  items: const [
                    DropdownMenuItem(
                      value: TranscriptTranslationMode.fast,
                      child: Text('Fast'),
                    ),
                    DropdownMenuItem(
                      value: TranscriptTranslationMode.fluent,
                      child: Text('Fluent'),
                    ),
                  ],
                  onChanged: (mode) {
                    if (mode != null) {
                      ref
                              .read(transcriptTranslationModeProvider.notifier)
                              .state =
                          mode;
                    }
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'English translation runs on your iPhone. Download Chinese–English once before using it offline.',
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
              ),
              TextButton(
                onPressed: _preparing ? null : _prepareTranslation,
                child: Text(
                  _preparing
                      ? 'Preparing translation…'
                      : 'Download Chinese–English',
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(_error!, style: TextStyle(color: colors.muted)),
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
    return SwitchListTile(
      title: Text(label, style: TextStyle(color: colors.text)),
      value: ref.watch(provider),
      activeTrackColor: colors.text,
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
            icon: Icon(Icons.remove, color: colors.text),
            onPressed: size <= 14
                ? null
                : () => ref.read(provider.notifier).state = size - 2,
          ),
          Text('${size.toInt()}', style: TextStyle(color: colors.text)),
          IconButton(
            tooltip: 'Increase $label',
            icon: Icon(Icons.add, color: colors.text),
            onPressed: size >= 32
                ? null
                : () => ref.read(provider.notifier).state = size + 2,
          ),
        ],
      ),
    );
  }
}
