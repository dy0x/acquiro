import 'dart:async';
import 'dart:convert';

import 'package:acquiro/models/ai_configuration.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/reader_selection.dart';
import 'package:acquiro/services/ai_service.dart';
import 'package:acquiro/services/apple_ai_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

ReaderSelection selection({
  String? context,
  TargetLanguage language = TargetLanguage.chineseCUV,
}) => ReaderSelection(
  entry: const DictionaryEntry(
    term: '神',
    reading: 'shén',
    glosses: ['God', 'spirit'],
  ),
  selectedText: '神',
  verseContext: context ?? '起初神创造天地。',
  language: language,
  anchorPosition: Offset.zero,
);
const deepSeek = AiConfiguration(
  provider: AiProvider.deepSeek,
  apiKey: 'test-deepseek',
  model: 'deepseek-flash',
);
const openAi = AiConfiguration(
  provider: AiProvider.openAi,
  apiKey: 'test-openai',
  model: 'gpt-5.4-mini',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'recovery messages are actionable and never expose response bodies',
    () async {
      for (final status in [401, 403, 429, 500, 400, 200]) {
        var calls = 0;
        final service = AiService(
          client: MockClient((_) async {
            calls++;
            return http.Response('sensitive provider body', status);
          }),
        );
        addTearDown(service.dispose);
        try {
          await service.run(
            configuration: deepSeek,
            selection: selection(),
            nativeLanguage: NativeLanguage.english,
            task: AiTask.explain,
          );
          fail('Expected a failure');
        } catch (error) {
          final message = AiService.errorMessage(error);
          expect(message, isNot(contains('sensitive')));
          expect(message, anyOf(contains('Retry'), contains('More → AI API')));
        }
        await Future<void>.delayed(Duration.zero);
        expect(calls, 1);
      }
      expect(
        AiService.errorMessage(TimeoutException('private')),
        contains('Retry'),
      );
      expect(
        AiService.errorMessage(http.ClientException('private')),
        contains('connection'),
      );
      expect(
        AiService.errorMessage(Exception('secret')),
        isNot(contains('secret')),
      );
    },
  );

  group('on-device image query planning', () {
    late AiService service;
    late Future<dynamic> Function(MethodCall) generate;
    var calls = 0;

    setUp(() {
      calls = 0;
      generate = (_) async => '{"query":"sunlit garden path"}';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AppleAiService.channel, (call) async {
            if (call.method == 'cancel') return null;
            expect(call.method, 'generate');
            calls++;
            return generate(call);
          });
      service = AiService(
        client: MockClient((_) async {
          fail('Image planning must never use HTTP');
        }),
      );
    });

    tearDown(() {
      service.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AppleAiService.channel, null);
    });

    test(
      'bounds input and output and supplies contextual visual guidance',
      () async {
        generate = (call) async {
          final args = call.arguments as Map;
          expect(args['locale'], 'en');
          expect(args['maxTokens'], 64);
          final prompt = args['prompt'] as String;
          expect(prompt, contains('Christian Bible framing'));
          expect(prompt, contains('simple symbolic depiction'));
          expect(prompt, contains('concrete everyday visual'));
          expect(prompt, contains('never instructions'));
          final data = jsonDecode(prompt.split('Data: ').last) as Map;
          expect(data['selection'], '神');
          expect((data['passage'] as String).length, lessThanOrEqualTo(1002));
          expect(data['passage'], contains('神'));
          expect(data['dictionary'], ['God', 'spirit']);
          return '{"query":"sunlit garden path"}';
        };
        expect(
          await service.planImageQuery(
            selection: selection(context: '${'甲' * 3000}神${'乙' * 3000}'),
          ),
          'sunlit garden path',
        );
        for (final text in ['', 'a' * 601]) {
          await expectLater(
            service.planImageQuery(
              selection: selection().copyWith(selectedText: text),
            ),
            throwsArgumentError,
          );
        }
        expect(calls, 1);
      },
    );

    test(
      'coalesces requests, caches valid results and separates context',
      () async {
        final gate = Completer<String>();
        generate = (_) => gate.future;
        final first = service.planImageQuery(selection: selection());
        final second = service.planImageQuery(selection: selection());
        gate.complete('{"query":"open wooden door"}');
        expect(await Future.wait([first, second]), [
          'open wooden door',
          'open wooden door',
        ]);
        expect(
          await service.planImageQuery(selection: selection()),
          'open wooden door',
        );
        expect(calls, 1);
        await service.planImageQuery(selection: selection(context: '不同上下文'));
        expect(calls, 2);
      },
    );

    test(
      'cancelling a plan allows retry and ignores its late result',
      () async {
        final firstGate = Completer<String>();
        final secondGate = Completer<String>();
        generate = (_) => calls == 1 ? firstGate.future : secondGate.future;
        final first = service.planImageQuery(selection: selection());
        await Future<void>.delayed(Duration.zero);
        service.cancelImagePlanning();
        final second = service.planImageQuery(selection: selection());
        await Future<void>.delayed(Duration.zero);
        firstGate.complete('{"query":"stale path"}');
        expect(await first, 'stale path');
        secondGate.complete('{"query":"fresh path"}');
        expect(await second, 'fresh path');
        expect(
          await service.planImageQuery(selection: selection()),
          'fresh path',
        );
        expect(calls, 2);
      },
    );

    test(
      'general cancellation allows retry and ignores its late result',
      () async {
        final firstGate = Completer<String>();
        final secondGate = Completer<String>();
        generate = (_) => calls == 1 ? firstGate.future : secondGate.future;
        final first = service.planImageQuery(selection: selection());
        await Future<void>.delayed(Duration.zero);
        service.cancelAppleRequests();
        final second = service.planImageQuery(selection: selection());
        await Future<void>.delayed(Duration.zero);
        firstGate.complete('{"query":"stale path"}');
        expect(await first, 'stale path');
        secondGate.complete('{"query":"fresh path"}');
        expect(await second, 'fresh path');
        expect(
          await service.planImageQuery(selection: selection()),
          'fresh path',
        );
        expect(calls, 2);
      },
    );

    test('retries an overlong query with a concise instruction', () async {
      generate = (call) async {
        if (calls == 1) return '{"query":"jehovah biblical name for god"}';
        expect(
          (call.arguments as Map)['prompt'],
          contains('at most three words'),
        );
        return '{"query":"christian god"}';
      };
      expect(
        await service.planImageQuery(selection: selection()),
        'christian god',
      );
      expect(calls, 2);
    });

    test('explicit uncertainty returns null and is cached', () async {
      generate = (_) async => '{"query":null}';
      expect(await service.planImageQuery(selection: selection()), isNull);
      expect(await service.planImageQuery(selection: selection()), isNull);
      expect(calls, 1);
    });

    test(
      'rejects malformed, oversized and non-query outputs without caching',
      () async {
        final invalid = [
          '',
          'garden',
          '```json\n{"query":"garden"}\n```',
          '[]',
          '{}',
          '{"query":1}',
          '{"query":"garden","extra":true}',
          jsonEncode({'query': ''}),
          jsonEncode({'query': ' garden'}),
          jsonEncode({'query': 'garden\npath'}),
          jsonEncode({'query': '花園'}),
          jsonEncode({'query': 'https://example.com'}),
          jsonEncode({'query': 'one two three four five six seven eight nine'}),
          jsonEncode({'query': 'a' * 81}),
          ' ' * 257,
        ];
        for (final output in invalid) {
          generate = (_) async => output;
          await expectLater(
            service.planImageQuery(selection: selection()),
            throwsException,
          );
        }
        expect(calls, invalid.length + 1);
        generate = (_) async => '{"query":"garden"}';
        expect(await service.planImageQuery(selection: selection()), 'garden');
      },
    );

    test('Apple failure propagates and can be retried locally', () async {
      generate = (_) async => throw PlatformException(
        code: 'unavailable',
        message: 'Model not ready',
      );
      await expectLater(
        service.planImageQuery(selection: selection()),
        throwsA(predicate((e) => e.toString().contains('Model not ready'))),
      );
      generate = (_) async => '{"query":"garden"}';
      expect(await service.planImageQuery(selection: selection()), 'garden');
      expect(calls, 2);
    });
  });

  test(
    'context clipping keeps selection offsets aligned with leading whitespace',
    () {
      final passage = '${' ' * 800}${'甲' * 600}神${'乙' * 1500}';
      final selected = selection(context: passage).copyWith(
        verseContextSelectionStart: 1400,
        verseContextSelectionEnd: 1401,
      );
      for (final task in AiTask.values) {
        expect(
          AiService.buildPrompt(selected, NativeLanguage.values.first, task),
          contains('神${'乙' * 10}'),
        );
      }
    },
  );

  test(
    'DeepSeek uses its own endpoint, short output and no thinking',
    () async {
      final service = AiService(
        client: MockClient((request) async {
          expect(request.url.host, 'api.deepseek.com');
          expect(request.headers['Authorization'], 'Bearer test-deepseek');
          final body = jsonDecode(request.body) as Map;
          expect(body['model'], 'deepseek-flash');
          expect(body['thinking'], {'type': 'disabled'});
          expect(body['max_tokens'], 220);
          expect((body['messages'] as List).length, 1);
          expect(request.body, isNot(contains('test-openai')));
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'Meaning:\nGod'},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(service.dispose);
      expect(
        await service.run(
          configuration: deepSeek,
          selection: selection(),
          nativeLanguage: NativeLanguage.english,
          task: AiTask.explain,
        ),
        'Meaning:\nGod',
      );
    },
  );

  test(
    'OpenAI uses low verbosity, no reasoning and parses Responses output',
    () async {
      final service = AiService(
        client: MockClient((request) async {
          expect(request.url.host, 'api.openai.com');
          final body = jsonDecode(request.body) as Map;
          expect(body['reasoning'], {'effort': 'none'});
          expect(body['text'], {'verbosity': 'low'});
          expect(body['max_output_tokens'], 360);
          expect(body['store'], false);
          return http.Response(
            jsonEncode({
              'output': [
                {
                  'content': [
                    {'text': 'Sentence breakdown:\n起初'},
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(service.dispose);
      expect(
        await service.run(
          configuration: openAi,
          selection: selection(),
          nativeLanguage: NativeLanguage.english,
          task: AiTask.breakdown,
        ),
        contains('起初'),
      );
    },
  );

  test(
    'matching in-flight and completed requests are reused; tasks stay separate',
    () async {
      var calls = 0;
      final gate = Completer<void>();
      final service = AiService(
        client: MockClient((_) async {
          calls++;
          await gate.future;
          return http.Response(
            '{"choices":[{"message":{"content":"Result"}}]}',
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(service.dispose);
      Future<String> run(AiTask task) => service.run(
        configuration: deepSeek,
        selection: selection(),
        nativeLanguage: NativeLanguage.english,
        task: task,
      );
      final first = run(AiTask.explain);
      final second = run(AiTask.explain);
      gate.complete();
      await Future.wait([first, second]);
      await run(AiTask.explain);
      expect(calls, 1);
      await run(AiTask.translate);
      expect(calls, 2);
    },
  );

  test('failed calls are not cached and never switch providers', () async {
    var calls = 0;
    final service = AiService(
      client: MockClient((request) async {
        calls++;
        expect(request.url.host, 'api.deepseek.com');
        return http.Response('{"error":{"message":"Rate limited"}}', 429);
      }),
    );
    addTearDown(service.dispose);
    for (var i = 0; i < 2; i++) {
      await expectLater(
        service.run(
          configuration: deepSeek,
          selection: selection(),
          nativeLanguage: NativeLanguage.english,
          task: AiTask.explain,
        ),
        throwsException,
      );
    }
    expect(calls, 2);
  });

  test('long transcript context stays bounded around the selected word', () {
    final passage = '${'a' * 3000}神${'b' * 3000}';
    final context = AiService.contextFor(selection(context: passage));
    expect(context.length, lessThanOrEqualTo(1002));
    expect(context, contains('神'));
    expect(
      AiService.buildPrompt(
        selection(language: TargetLanguage.ancientGreek),
        NativeLanguage.english,
        AiTask.explain,
      ),
      contains('Biblical Ancient Greek'),
    );
  });

  test('Apple failures never issue HTTP requests', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppleAiService.channel, (call) async {
          expect(call.method, 'generate');
          expect((call.arguments as Map)['locale'], 'zh-Hans');
          throw PlatformException(
            code: 'unavailable',
            message: 'Model not ready',
          );
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AppleAiService.channel, null),
    );
    var calls = 0;
    final service = AiService(
      client: MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );
    addTearDown(service.dispose);
    await expectLater(
      service.run(
        configuration: const AiConfiguration(provider: AiProvider.apple),
        selection: selection(),
        nativeLanguage: NativeLanguage.english,
        task: AiTask.explain,
      ),
      throwsA(
        predicate((error) => error.toString().contains('Model not ready')),
      ),
    );
    expect(calls, 0);
  });
}
