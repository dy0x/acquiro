import 'package:flutter/services.dart';

class WordAudioService {
  static const channel = MethodChannel('acquiro/word_audio');

  Future<String?> voice() => channel.invokeMethod<String>('availability');

  Future<void> speak(String text, {bool slow = false}) =>
      channel.invokeMethod<void>('speak', {'text': text, 'slow': slow});

  Future<void> stop() => channel.invokeMethod<void>('stop');

  Future<bool> openSettings() async =>
      await channel.invokeMethod<bool>('openSettings') ?? false;
}
