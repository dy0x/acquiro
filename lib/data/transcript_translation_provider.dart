import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TranscriptTranslationService {
  static const _channel = MethodChannel('acquiro/translation');

  Future<void> prepare(String locale) =>
      _channel.invokeMethod<void>('prepare', {'locale': locale});

  Future<String> translate(String text, String locale) async =>
      await _channel.invokeMethod<String>('translate', {
        'text': text,
        'locale': locale,
      }) ??
      '';
}

final transcriptTranslationServiceProvider = Provider(
  (ref) => TranscriptTranslationService(),
);

final transcriptTranslationProvider = FutureProvider.autoDispose
    .family<String, ({String text, String locale, bool isFinal, int revision})>(
      (ref, request) async {
        final service = ref.watch(transcriptTranslationServiceProvider);
        var disposed = false;
        ref.onDispose(() => disposed = true);
        if (!request.isFinal) {
          await Future<void>.delayed(const Duration(milliseconds: 800));
          if (disposed) return '';
        }
        return service.translate(request.text, request.locale);
      },
    );

final transcriptTranslationRevisionProvider = StateProvider<int>((ref) => 0);
