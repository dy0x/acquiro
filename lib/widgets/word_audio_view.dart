import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../services/native_list_sheet.dart';
import '../services/word_audio_service.dart';
import '../theme/app_theme.dart';
import 'platform_skin.dart';
import 'native_menu_button.dart';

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
              title: voice.label,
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
                          voice.label,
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
        'Word audio currently supports Mandarin Chinese.',
        style: TextStyle(color: colors.muted),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.word != null) ...[
          Tooltip(
            message: _playing ? 'Stop audio' : 'Play word',
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: colors.text,
                foregroundColor: colors.background,
                disabledBackgroundColor: colors.divider,
                disabledForegroundColor: colors.muted,
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: _playing
                  ? _stop
                  : _checking || _voice == null
                  ? null
                  : () => _play(false),
              icon: Icon(
                _playing ? CupertinoIcons.stop_fill : CupertinoIcons.play_fill,
              ),
              label: Text(
                _playing
                    ? 'Stop audio'
                    : _checking
                    ? 'Loading voices…'
                    : 'Play word',
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (widget.word == null)
          Text(
            'Word audio',
            style: TextStyle(color: colors.text, fontWeight: FontWeight.w600),
          ),
        const SizedBox(height: 8),
        if (widget.word == null)
          Text(
            'Uses Apple speech offline. A Mandarin voice must be installed on your iPhone. Apple Intelligence is not required.',
            style: TextStyle(color: colors.muted, height: 1.5),
          ),
        const SizedBox(height: 8),
        if (widget.word == null || _checking || _voice == null)
          Text(
            _checking
                ? 'Checking Mandarin voices…'
                : _voice == null
                ? 'No Mandarin voice installed.'
                : 'Selected voice',
            style: TextStyle(color: colors.text),
          ),
        if (_voices.isNotEmpty) ...[
          const SizedBox(height: 12),
          if (widget.word != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Voice', style: TextStyle(color: colors.muted)),
              subtitle: Text(
                _voices
                        .where((voice) => voice.id == _voice)
                        .firstOrNull
                        ?.label ??
                    'Choose a voice',
                style: TextStyle(color: colors.text),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(CupertinoIcons.chevron_right, color: colors.text),
              onTap: _playing ? null : _chooseVoice,
            )
          else
            Row(
              children: [
                Expanded(
                  child: NativeMenuButton<String?>(
                    label: 'Mandarin voice',
                    selected: _voice,
                    enabled: !_playing,
                    items: [
                      for (final voice in _voices)
                        NativeMenuItem(voice.id, voice.label),
                    ],
                    onSelected: (id) => _selectVoice(id!),
                  ),
                ),
                Tooltip(
                  message: _playing ? 'Stop audio' : 'Preview voice',
                  child: SkinButton(
                    style: SkinButtonStyle.plain,
                    onPressed: _playing
                        ? _stop
                        : _checking || _voice == null
                        ? null
                        : _preview,
                    child: Text(_playing ? 'Stop audio' : 'Preview voice'),
                  ),
                ),
              ],
            ),
        ],
        const SizedBox(height: 8),
        if (widget.word == null || (!_checking && _voices.isEmpty))
          Text(
            'To download a Mandarin voice: Settings → Accessibility → Read & Speak (Spoken Content on older iOS) → Voices → Chinese → Mandarin. You do not need to turn on Speak Screen or VoiceOver.',
            style: TextStyle(color: colors.muted, height: 1.5),
          ),
        if (_error != null)
          Text(_error!, style: TextStyle(color: colors.muted)),
      ],
    );
  }
}
