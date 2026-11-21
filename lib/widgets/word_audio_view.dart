import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../services/native_list_sheet.dart';
import '../services/glass_presenter.dart';
import '../services/word_audio_service.dart';
import '../theme/app_theme.dart';
import 'platform_skin.dart';
import 'native_menu_button.dart';

String audioVoiceLabel(String label) {
  for (final quality in ['Premium', 'Enhanced']) {
    final suffix = ' · $quality';
    if (label.endsWith(suffix) && label.contains('($quality)')) {
      return label.substring(0, label.length - suffix.length);
    }
  }
  return label;
}

class WordAudioView extends StatefulWidget {
  final String? word;
  final bool supported;

  const WordAudioView({super.key, this.word, this.supported = true});

  @override
  State<WordAudioView> createState() => _WordAudioViewState();
}

class _WordAudioViewState extends State<WordAudioView>
    with WidgetsBindingObserver {
  final _service = WordAudioService();
  List<MandarinVoice> _voices = [];
  String? _voice;
  String? _error;
  bool _checking = true;
  bool _playing = false;
  int _voiceCheck = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkVoice();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkVoice();
  }

  @override
  void didUpdateWidget(WordAudioView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word != widget.word) {
      if (_playing) _stop();
      _checkVoice();
    }
  }

  Future<void> _checkVoice() async {
    final check = ++_voiceCheck;
    setState(() {
      _checking = true;
      _voice = null;
    });
    try {
      final voices = await _service.voices();
      final savedId = await _service.selectedVoiceId();
      final voice = voices.any((voice) => voice.id == savedId)
          ? savedId
          : voices.firstOrNull?.id;
      if (mounted && check == _voiceCheck) {
        setState(() {
          _voices = voices;
          _voice = voice;
          _checking = false;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted && check == _voiceCheck) {
        setState(() {
          _checking = false;
          _error = 'Apple word audio is available in the iPhone app.';
        });
      }
    }
  }

  Future<void> _play(bool slow) async {
    setState(() {
      _playing = true;
      _error = null;
    });
    try {
      await _service.speak(
        widget.word ?? '你好，很高兴认识你。',
        slow: slow,
        voiceId: _voice,
      );
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not play word audio.');
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  Future<void> _selectVoice(String id) async {
    ++_voiceCheck;
    try {
      await _service.selectVoice(id);
      if (mounted) {
        setState(() {
          _voice = id;
          _checking = false;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _checking = false;
          _error = 'Could not save the selected voice.';
        });
      }
    }
  }

  Future<void> _chooseVoice() async {
    if (useNativeSheets) {
      final result = await NativeListSheet.show(
        context,
        title: 'Mandarin voice',
        allowLarge: false,
        rows: [
          for (final voice in _voices)
            NativeListRow(
              id: voice.id,
              title: audioVoiceLabel(voice.label),
              checked: voice.id == _voice,
              tappable: true,
            ),
        ],
      );
      if (result case NativeListSelected(:final id) when mounted) {
        await _selectVoice(id);
      }
      return;
    }
    final colors = AppColors.of(context);
    final id = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: colors.surface,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.65,
          child: Column(
            children: [
              ListTile(
                title: Text(
                  'Mandarin voice',
                  style: TextStyle(color: colors.text),
                ),
                trailing: IconButton(
                  tooltip: 'Close',
                  icon: Icon(CupertinoIcons.xmark, color: colors.text),
                  onPressed: () => context.pop(),
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (final voice in _voices)
                      ListTile(
                        title: Text(
                          audioVoiceLabel(voice.label),
                          style: TextStyle(color: colors.text),
                        ),
                        selected: voice.id == _voice,
                        trailing: voice.id == _voice
                            ? Icon(CupertinoIcons.checkmark, color: colors.text)
                            : null,
                        onTap: () => context.pop(voice.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (id != null && mounted) await _selectVoice(id);
  }

  Future<void> _preview() async {
    setState(() {
      _playing = true;
      _error = null;
    });
    try {
      await _service.speak('你好，很高兴认识你。', voiceId: _voice);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not preview this voice.');
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  Future<void> _stop() async {
    try {
      await _service.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_playing) _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (!widget.supported) {
      return Text(
        'Word audio supports Mandarin only.',
        style: TextStyle(color: colors.muted),
      );
    }
    final selectedLabel = _voices
        .where((voice) => voice.id == _voice)
        .firstOrNull
        ?.label;
    final displayLabel = selectedLabel == null
        ? null
        : audioVoiceLabel(selectedLabel);
    Widget caption(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
      child: Text(text, style: TextStyle(color: colors.muted, height: 1.5)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.word != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Tooltip(
              message: _playing ? 'Stop audio' : 'Play word',
              child: SkinButton(
                onPressed: _playing
                    ? _stop
                    : _checking || _voice == null
                    ? null
                    : () => _play(false),
                icon: _playing
                    ? CupertinoIcons.stop_fill
                    : CupertinoIcons.play_fill,
                child: Text(
                  _playing
                      ? 'Stop audio'
                      : _checking
                      ? 'Loading voices…'
                      : 'Play word',
                ),
              ),
            ),
          ),
        if (widget.word != null) const SizedBox(height: 16),
        if (widget.word == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 24, 32, 8),
            child: Text(
              'Mandarin voice',
              style: TextStyle(
                color: colors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            color: colors.groupedFill,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(12),
            child: Column(
              children:
                  [
                        if (_checking)
                          const SkinTile(
                            minHeight: 52,
                            icon: CupertinoIcons.speaker_2,
                            label: 'Checking voices…',
                            trailing: SkinSpinner(),
                          )
                        else if (_voice == null)
                          const SkinTile(
                            minHeight: 52,
                            icon: CupertinoIcons.speaker_2,
                            label: 'No Mandarin voice installed',
                          )
                        else ...[
                          SkinTile(
                            minHeight: 52,
                            icon: CupertinoIcons.speaker_2,
                            label: 'Voice',
                            subtitle: widget.word != null
                                ? displayLabel ?? 'Choose a voice'
                                : null,
                            onTap: widget.word != null && !_playing
                                ? _chooseVoice
                                : null,
                            trailing: widget.word != null
                                ? Icon(
                                    CupertinoIcons.chevron_right,
                                    size: 18,
                                    color: colors.verseNumber,
                                  )
                                : Expanded(
                                    flex: 3,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: NativeMenuButton<String?>(
                                        label: 'Mandarin voice',
                                        selected: _voice,
                                        enabled: !_playing,
                                        items: [
                                          for (final voice in _voices)
                                            NativeMenuItem(
                                              voice.id,
                                              audioVoiceLabel(voice.label),
                                            ),
                                        ],
                                        onSelected: (id) => _selectVoice(id!),
                                      ),
                                    ),
                                  ),
                          ),
                          if (widget.word == null)
                            Tooltip(
                              message: _playing
                                  ? 'Stop audio'
                                  : 'Preview voice',
                              child: SkinTile(
                                minHeight: 52,
                                icon: _playing
                                    ? CupertinoIcons.stop_fill
                                    : CupertinoIcons.play_fill,
                                label: _playing ? 'Stop' : 'Preview voice',
                                trailing: const SizedBox.shrink(),
                                onTap: _checking || _voice == null
                                    ? null
                                    : _playing
                                    ? _stop
                                    : _preview,
                              ),
                            ),
                        ],
                        if (!_checking &&
                            (widget.word == null || _voice == null))
                          SkinTile(
                            minHeight: 52,
                            icon: CupertinoIcons.info,
                            label: 'Add more voices',
                            onTap: () => GlassPresenter.showAlert(
                              context,
                              const GlassAlert(
                                title: 'Add a Mandarin voice',
                                message:
                                    'Open Settings › Accessibility › Read & Speak › Voices › Chinese, then download a Mandarin voice. Come back here and reopen this screen.',
                                actions: [GlassAction('ok', 'OK')],
                              ),
                            ),
                          ),
                      ]
                      .expand(
                        (row) => [
                          row,
                          Divider(
                            height: 0.5,
                            thickness: 0.5,
                            indent: 50,
                            color: colors.border,
                          ),
                        ],
                      )
                      .toList()
                    ..removeLast(),
            ),
          ),
        ),
        if (widget.word == null && (_checking || _voice != null))
          caption('Plays offline with Apple speech.'),
        if (_error != null) caption(_error!),
      ],
    );
  }
}
