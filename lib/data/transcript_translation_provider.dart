import 'dart:async';

import 'preferences.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TranscriptTranslationService {
  static const _channel = MethodChannel('acquiro/translation');

  Future<String> resourceStatus(String locale) async =>
      await _channel.invokeMethod<String>('resourceStatus', {
        'locale': locale,
      }) ??
      'unavailable';

  Future<void> prepare(String locale) =>
      _channel.invokeMethod<void>('prepare', {'locale': locale});

  Future<String> translate(
    String text,
    String locale, {
    TranscriptTranslationMode mode = TranscriptTranslationMode.fast,
  }) async =>
      await _channel.invokeMethod<String>('translate', {
        'text': text,
        'locale': locale,
        'mode': mode.name,
      }) ??
      '';
}

final transcriptTranslationServiceProvider = Provider(
  (ref) => TranscriptTranslationService(),
);

class TranscriptTranslationQueue {
  final TranscriptTranslationService service;
  Future<void> _tail = Future.value();
  final _cache = <(String, String), String>{};

  int _cacheRevision = 0;

  void clearCache() {
    _cacheRevision++;
    _cache.clear();
  }

  TranscriptTranslationQueue(
    this.service, {
    this.mode = TranscriptTranslationMode.fast,
  });

  final TranscriptTranslationMode mode;

  Future<String> translate(
    String text,
    String locale,
    bool Function() cancelled,
  ) {
    final key = (locale, text);
    final result = _tail.then((_) async {
      if (cancelled()) return '';
      final cached = _cache.remove(key);
      if (cached != null) {
        _cache[key] = cached;
        return cached;
      }
      final revision = _cacheRevision;
      final translated = await service.translate(text, locale, mode: mode);
      if (revision != _cacheRevision) return translated;
      _cache[key] = translated;
      if (_cache.length > 128) _cache.remove(_cache.keys.first);
      return translated;
    });
    _tail = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return result;
  }
}

final transcriptTranslationQueueProvider = Provider((ref) {
  final queue = TranscriptTranslationQueue(
    ref.watch(transcriptTranslationServiceProvider),
    mode: ref.watch(transcriptTranslationModeProvider),
  );
  ref.listen(
    transcriptTranslationRevisionProvider,
    (_, _) => queue.clearCache(),
  );
  return queue;
});

final transcriptTranslationProvider = FutureProvider.autoDispose
    .family<String, ({String text, String locale, bool isFinal, int revision})>(
      (ref, request) async {
        final queue = ref.watch(transcriptTranslationQueueProvider);
        var disposed = false;
        ref.onDispose(() => disposed = true);
        if (!request.isFinal) {
          final completePhrase = RegExp(
            r'[。！？!?；;]\s*$',
          ).hasMatch(request.text);
          await Future<void>.delayed(
            Duration(milliseconds: completePhrase ? 250 : 800),
          );
          if (disposed) return '';
        }
        return queue.translate(request.text, request.locale, () => disposed);
      },
    );

final transcriptTranslationRevisionProvider = StateProvider<int>((ref) => 0);
