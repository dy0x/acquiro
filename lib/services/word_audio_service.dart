import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MandarinVoice {
  final String id;
  final String name;
  final String language;
  final String gender;
  final String quality;

  MandarinVoice(Map<dynamic, dynamic> values)
    : id = values['id'] as String,
      name = values['name'] as String,
      language = values['language'] as String,
      gender = values['gender'] as String? ?? '',
      quality = values['quality'] as String? ?? '';

  String get label => [
    name,
    language,
    if (gender.isNotEmpty) gender,
    if (quality.isNotEmpty) quality,
  ].join(' · ');
}

class WordAudioService {
  static const channel = MethodChannel('acquiro/word_audio');
  static const _voiceKey = 'mandarinVoiceId';

  Future<List<MandarinVoice>> voices() async {
    final values = await channel.invokeListMethod<dynamic>('voices') ?? [];
    return values.map((value) => MandarinVoice(value as Map)).toList();
  }

  Future<String?> selectedVoiceId() async =>
      (await SharedPreferences.getInstance()).getString(_voiceKey);

  Future<void> selectVoice(String id) async {
    await (await SharedPreferences.getInstance()).setString(_voiceKey, id);
  }

  Future<String?> voice() => channel.invokeMethod<String>('availability');

  Future<void> speak(String text, {bool slow = false, String? voiceId}) async {
    await channel.invokeMethod<void>('speak', {
      'text': text,
      'slow': slow,
      'voiceId': voiceId ?? await selectedVoiceId(),
    });
  }

  Future<void> stop() => channel.invokeMethod<void>('stop');

  Future<bool> openSettings() async =>
      await channel.invokeMethod<bool>('openSettings') ?? false;
}
