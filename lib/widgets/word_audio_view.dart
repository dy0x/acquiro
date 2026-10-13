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
      final voice = await _service.voice();
      if (mounted) {
        setState(() {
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
      await _service.speak(widget.word ?? '你好', slow: slow);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not play word audio.');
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
          'Uses Apple speech offline. A Mandarin voice must be installed on your iPhone. Apple Intelligence is not required.',
          style: TextStyle(color: colors.muted, height: 1.5),
        ),
        const SizedBox(height: 8),
        Text(
          _checking
              ? 'Checking Mandarin voices…'
              : _voice == null
              ? 'No Mandarin voice available.'
              : 'Ready · $_voice',
          style: TextStyle(color: colors.text),
        ),
        const SizedBox(height: 8),
        Text(
          'To download a voice: Settings → Accessibility → Read & Speak (Spoken Content on older iOS) → Voices → Chinese → Mandarin. You do not need to turn on Speak Screen or VoiceOver.\n\nOpen Settings opens Acquiro’s settings; navigate to Accessibility from there.',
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
