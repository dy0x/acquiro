import 'package:flutter/services.dart';

class AppleAiService {
  static const channel = MethodChannel('acquiro/apple_ai');

  Future<String> availability() async {
    try {
      return await channel.invokeMethod<String>('availability') ??
          'Apple AI is unavailable.';
    } on MissingPluginException {
      return 'Apple on-device AI requires a compatible iPhone with iOS 26 or later.';
    } on PlatformException catch (error) {
      return error.message ?? 'Apple AI is unavailable.';
    }
  }

  Future<void> cancel() async {
    try {
      await channel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  Future<String> generate({
    required String prompt,
    required String locale,
    required int maxTokens,
  }) async {
    try {
      final response = await channel.invokeMethod<String>('generate', {
        'prompt': prompt,
        'locale': locale,
        'maxTokens': maxTokens,
      });
      if (response == null || response.trim().isEmpty) {
        throw Exception('Apple AI returned an empty response.');
      }
      return response.trim();
    } on MissingPluginException {
      throw Exception(
        'Apple AI is unavailable on this device. Choose a provider in More → AI API.',
      );
    } on PlatformException catch (error) {
      throw Exception(
        error.message ?? 'Apple AI could not complete this request.',
      );
    }
  }
}
