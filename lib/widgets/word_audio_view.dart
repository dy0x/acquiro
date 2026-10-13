import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/word_audio_service.dart';
import '../theme/app_theme.dart';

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
    if (oldWidget.word != widget.word && _playing) _stop();
  }

  Future<void> _checkVoice() async {
    try {
      final voices = await _service.voices();
      final savedId = await _service.selectedVoiceId();
      final voice = voices.any((voice) => voice.id == savedId)
          ? savedId
          : voices.firstOrNull?.id;
      if (mounted) {
        setState(() {
          _voices = voices;
          _voice = voice;
          _checking = false;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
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
    try {
      await _service.selectVoice(id);
      if (mounted) setState(() => _voice = id);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save the selected voice.');
      }
    }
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

  Future<void> _openSettings() async {
    try {
      if (await _service.openSettings()) return;
    } catch (_) {}
    if (mounted) {
      setState(
        () => _error = 'Open the Settings app and follow the path above.',
      );
    }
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
        Text(
          'Word audio',
          style: TextStyle(color: colors.text, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          'Uses Apple speech offline. An Enhanced or Premium Mandarin voice must be installed on your iPhone. Apple Intelligence is not required.',
          style: TextStyle(color: colors.muted, height: 1.5),
        ),
        const SizedBox(height: 8),
        Text(
          _checking
              ? 'Checking Mandarin voices…'
              : _voice == null
              ? 'No Enhanced or Premium Mandarin voice installed.'
              : 'Mandarin voice ready.',
          style: TextStyle(color: colors.text),
        ),
        if (_voices.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey(_voice),
                  initialValue: _voice,
                  isExpanded: true,
                  dropdownColor: colors.surface,
                  style: TextStyle(color: colors.text),
                  decoration: const InputDecoration(
                    labelText: 'Mandarin voice',
                  ),
                  items: [
                    for (final voice in _voices)
                      DropdownMenuItem(
                        value: voice.id,
                        child: Text(
                          voice.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _playing
                      ? null
                      : (id) {
                          if (id != null) _selectVoice(id);
                        },
                ),
              ),
              IconButton(
                tooltip: 'Preview voice',
                onPressed: _playing ? null : _preview,
                icon: Icon(Icons.play_arrow_rounded, color: colors.text),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Only Enhanced and Premium voices are shown. To download one: Settings → Accessibility → Read & Speak (Spoken Content on older iOS) → Voices → Chinese → Mandarin → choose an Enhanced or Premium voice. You do not need to turn on Speak Screen or VoiceOver.\n\nOpen Settings opens Acquiro’s settings; navigate to Accessibility from there.',
          style: TextStyle(color: colors.muted, height: 1.5),
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: _voice == null || _playing ? null : () => _play(false),
              icon: const Icon(Icons.volume_up_rounded),
              label: Text(
                widget.word == null ? 'Test Mandarin voice' : 'Play word',
              ),
            ),
            if (widget.word != null)
              TextButton(
                onPressed: _voice == null || _playing
                    ? null
                    : () => _play(true),
                child: const Text('Play slowly'),
              ),
            if (_playing)
              TextButton(onPressed: _stop, child: const Text('Stop')),
            TextButton(
              onPressed: _openSettings,
              child: const Text('Open Settings'),
            ),
            TextButton(
              onPressed: _checkVoice,
              child: const Text('Check again'),
            ),
          ],
        ),
        if (_error != null)
          Text(_error!, style: TextStyle(color: colors.muted)),
      ],
    );
  }
}
