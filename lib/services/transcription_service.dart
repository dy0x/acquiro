import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/transcript.dart';

abstract class TranscriptionService {
  Stream<Map<dynamic, dynamic>> get events;
  Future<TranscriptionCapabilities> capabilities();
  Future<void> prepareLocale(String locale);
  Future<Map<dynamic, dynamic>> startSession(String locale);
  Future<Map<dynamic, dynamic>> pauseSession();
  Future<Map<dynamic, dynamic>> resumeSession();
  Future<Map<dynamic, dynamic>> stopSession();
  Future<Map<dynamic, dynamic>> getSnapshot();
  Future<List<TranscriptSession>> listSessions();
  Future<TranscriptSession?> readSession(String id);
  Future<void> deleteSession(String id);
}

class AppleTranscriptionService implements TranscriptionService {
  static const _methods = MethodChannel('acquiro/transcription');
  static const _events = EventChannel('acquiro/transcription/events');

  @override
  Stream<Map<dynamic, dynamic>> get events => _events
      .receiveBroadcastStream()
      .map((event) => event as Map<dynamic, dynamic>);

  @override
  Future<TranscriptionCapabilities> capabilities() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return const TranscriptionCapabilities(
        supported: false,
        reason:
            'Live transcription is available on supported iPhones with iOS 26 or later.',
      );
    }
    try {
      return TranscriptionCapabilities.fromMap(
        (await _methods.invokeMapMethod<dynamic, dynamic>('capabilities'))!,
      );
    } on MissingPluginException {
      return const TranscriptionCapabilities(
        supported: false,
        reason: 'Transcription is unavailable in this build.',
      );
    }
  }

  @override
  Future<void> prepareLocale(String locale) =>
      _methods.invokeMethod<void>('prepareLocale', {'locale': locale});

  @override
  Future<Map<dynamic, dynamic>> startSession(String locale) async =>
      (await _methods.invokeMapMethod<dynamic, dynamic>('startSession', {
        'locale': locale,
      }))!;

  @override
  Future<Map<dynamic, dynamic>> pauseSession() async =>
      (await _methods.invokeMapMethod<dynamic, dynamic>('pauseSession'))!;

  @override
  Future<Map<dynamic, dynamic>> resumeSession() async =>
      (await _methods.invokeMapMethod<dynamic, dynamic>('resumeSession'))!;

  @override
  Future<Map<dynamic, dynamic>> stopSession() async =>
      (await _methods.invokeMapMethod<dynamic, dynamic>('stopSession'))!;

  @override
  Future<Map<dynamic, dynamic>> getSnapshot() async =>
      (await _methods.invokeMapMethod<dynamic, dynamic>('getSnapshot'))!;

  @override
  Future<List<TranscriptSession>> listSessions() async {
    final sessions = await _methods.invokeListMethod<dynamic>('listSessions');
    return (sessions ?? const [])
        .map((item) => TranscriptSession.fromMap(item as Map))
        .toList(growable: false);
  }

  @override
  Future<TranscriptSession?> readSession(String id) async {
    final session = await _methods.invokeMapMethod<dynamic, dynamic>(
      'readSession',
      {'id': id},
    );
    return session == null ? null : TranscriptSession.fromMap(session);
  }

  @override
  Future<void> deleteSession(String id) =>
      _methods.invokeMethod<void>('deleteSession', {'id': id});
}
