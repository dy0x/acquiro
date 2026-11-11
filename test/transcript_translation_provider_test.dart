import 'package:acquiro/data/preferences.dart';
import 'dart:async';

import 'package:acquiro/data/transcript_translation_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Translator extends TranscriptTranslationService {
  final requests = <String>[];

  @override
  Future<String> translate(
    String text,
    String locale, {
    TranscriptTranslationMode mode = TranscriptTranslationMode.fast,
  }) async {
    requests.add(text);
    return 'English: $text';
  }
}

void main() {
  test('cache clear excludes translations already in flight', () async {
    final service = _BlockingTranslator();
    final queue = TranscriptTranslationQueue(service);
    final first = queue.translate('神爱世人。', 'zh-CN', () => false);
    await Future<void>.delayed(Duration.zero);
    queue.clearCache();
    service.gate.complete();
    await first;
    await queue.translate('神爱世人。', 'zh-CN', () => false);
    expect(service.requests, ['神爱世人。', '神爱世人。']);
  });

  testWidgets(
    'controlled latency comparison uses the same text and 30ms translator',
    (tester) async {
      final baseline = _TimedTranslator();
      final improved = _TimedTranslator();
      final started = tester.binding.clock.now();
      Duration? oldElapsed;
      Duration? newElapsed;
      final oldRequest = Future<void>.delayed(const Duration(milliseconds: 800))
          .then((_) => baseline.translate('神爱世人。', 'zh-CN'))
          .then(
            (_) => oldElapsed = tester.binding.clock.now().difference(started),
          );
      final container = ProviderContainer(
        overrides: [
          transcriptTranslationServiceProvider.overrideWithValue(improved),
        ],
      );
      container.listen(
        transcriptTranslationProvider((
          text: '神爱世人。',
          locale: 'zh-CN',
          isFinal: false,
          revision: 0,
        )),
        (_, next) {
          if (next.hasValue) {
            newElapsed = tester.binding.clock.now().difference(started);
          }
        },
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 30));
      expect(newElapsed, const Duration(milliseconds: 280));
      await tester.pump(const Duration(milliseconds: 520));
      await tester.pump(const Duration(milliseconds: 30));
      await oldRequest;
      expect(oldElapsed, const Duration(milliseconds: 830));
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  test(
    'queue serializes native work, skips obsolete work, and reuses results',
    () async {
      final service = _BlockingTranslator();
      final queue = TranscriptTranslationQueue(service);
      final first = queue.translate('第一句。', 'zh-CN', () => false);
      var obsolete = false;
      final stale = queue.translate('旧文本', 'zh-CN', () => obsolete);
      final latest = queue.translate('第二句。', 'zh-CN', () => false);
      await Future<void>.delayed(Duration.zero);
      expect(service.requests, ['第一句。']);
      obsolete = true;
      service.gate.complete();
      expect(await first, '第一句。');
      expect(await stale, '');
      expect(await latest, '第二句。');
      expect(service.requests, ['第一句。', '第二句。']);
      expect(await queue.translate('第一句。', 'zh-CN', () => false), '第一句。');
      expect(service.requests, hasLength(2));
    },
  );

  testWidgets(
    'complete phrases dispatch at 250ms; unstable text still waits 800ms',
    (tester) async {
      final service = _Translator();
      final container = ProviderContainer(
        overrides: [
          transcriptTranslationServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);
      [
        for (final text in ['神爱世人。', '未完成'])
          container.listen(
            transcriptTranslationProvider((
              text: text,
              locale: 'zh-CN',
              isFinal: false,
              revision: 0,
            )),
            (_, _) {},
          ),
      ];
      await tester.pump(const Duration(milliseconds: 249));
      expect(service.requests, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(service.requests, ['神爱世人。']);
      await tester.pump(const Duration(milliseconds: 550));
      expect(service.requests, ['神爱世人。', '未完成']);
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets('superseded partial text is not sent for translation', (
    tester,
  ) async {
    final service = _Translator();
    final container = ProviderContainer(
      overrides: [
        transcriptTranslationServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    final first = container.listen(
      transcriptTranslationProvider((
        text: '神',
        locale: 'zh-TW',
        isFinal: false,
        revision: 0,
      )),
      (_, _) {},
    );
    await tester.pump(const Duration(milliseconds: 400));
    first.close();
    container.listen(
      transcriptTranslationProvider((
        text: '神爱',
        locale: 'zh-TW',
        isFinal: false,
        revision: 0,
      )),
      (_, _) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(service.requests, ['神爱']);
  });

  test('final text translates immediately', () async {
    final service = _Translator();
    final container = ProviderContainer(
      overrides: [
        transcriptTranslationServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    final result = await container.read(
      transcriptTranslationProvider((
        text: '神',
        locale: 'zh-CN',
        isFinal: true,
        revision: 0,
      )).future,
    );
    expect(result, 'English: 神');
    expect(service.requests, ['神']);
  });
}

class _BlockingTranslator extends TranscriptTranslationService {
  final requests = <String>[];
  final gate = Completer<void>();
  @override
  Future<String> translate(
    String text,
    String locale, {
    TranscriptTranslationMode mode = TranscriptTranslationMode.fast,
  }) async {
    requests.add(text);
    if (requests.length == 1) await gate.future;
    return text;
  }
}

class _TimedTranslator extends TranscriptTranslationService {
  @override
  Future<String> translate(
    String text,
    String locale, {
    TranscriptTranslationMode mode = TranscriptTranslationMode.fast,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return 'God loves the world.';
  }
}
