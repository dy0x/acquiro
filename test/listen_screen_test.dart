import 'dart:async';

import 'package:acquiro/data/dictionary_repository.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/data/transcription_provider.dart';
import 'package:acquiro/models/dictionary_entry.dart';
import 'package:acquiro/models/transcript.dart';
import 'package:acquiro/screens/listen_screen.dart';
import 'package:acquiro/services/segmentation_service.dart';
import 'package:acquiro/services/transcription_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/tappable_chinese_text.dart';
import 'package:acquiro/widgets/transcript_settings_sheet.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:acquiro/widgets/platform_skin.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Speech implements TranscriptionService {
  final bus = StreamController<Map<dynamic, dynamic>>.broadcast();
  final bool supported;
  int starts = 0;
  int reads = 0;
  bool failRead = false;
  bool failHistory = false;
  final readIds = <String>[];
  int stops = 0;
  String status = 'idle';
  Map<String, dynamic>? session;
  _Speech({this.supported = true});

  Map<dynamic, dynamic> get snapshot => {'state': status, 'session': session};
  @override
  Stream<Map<dynamic, dynamic>> get events => bus.stream;
  @override
  Future<TranscriptionCapabilities> capabilities() async =>
      TranscriptionCapabilities(
        supported: supported,
        reason: supported ? null : 'Requires a supported iPhone.',
        locales: supported
            ? const [TranscriptionLocale(id: 'zh-CN', name: 'Mandarin')]
            : const [],
      );
  @override
  Future<void> prepareLocale(String locale) async {}
  @override
  Future<Map<dynamic, dynamic>> startSession(String locale) async {
    starts++;
    status = 'recording';
    session = {
      'id': 'session',
      'title': 'Sermon',
      'locale': locale,
      'startedAt': '2026-10-03T00:00:00Z',
      'segments': <Map<String, dynamic>>[],
    };
    return snapshot;
  }

  void speech(String id, String text, {bool finalText = false}) {
    final segment = {
      'id': id,
      'text': text,
      'startMs': 0,
      'endMs': 1000,
      'isFinal': finalText,
    };
    final segments = session!['segments'] as List<Map<String, dynamic>>;
    segments.removeWhere((s) => s['id'] == id);
    segments.add(segment);
    bus.add({'type': 'segment', 'sessionId': 'session', 'segment': segment});
  }

  @override
  Future<Map<dynamic, dynamic>> pauseSession() async {
    status = 'paused';
    return snapshot;
  }

  @override
  Future<Map<dynamic, dynamic>> resumeSession() async {
    status = 'recording';
    return snapshot;
  }

  @override
  Future<Map<dynamic, dynamic>> stopSession() async {
    stops++;
    status = 'completed';
    return snapshot;
  }

  @override
  Future<Map<dynamic, dynamic>> getSnapshot() async => snapshot;
  @override
  Future<List<TranscriptSession>> listSessions() async {
    if (failHistory) throw StateError('history failed');
    return session == null ? [] : [TranscriptSession.fromMap(session!)];
  }

  @override
  Future<TranscriptSession?> readSession(String id) async {
    reads++;
    readIds.add(id);
    if (failRead) throw StateError('load failed');
    return session == null ? null : TranscriptSession.fromMap(session!);
  }

  @override
  Future<void> deleteSession(String id) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'flutter/assets',
          (message) async =>
              const StandardMessageCodec().encodeMessage(<String, dynamic>{}),
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', null);
  });

  Future<void> mount(
    WidgetTester tester,
    _Speech service, {
    Widget child = const ListenScreen(),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          transcriptionServiceProvider.overrideWithValue(service),
          segmentationServiceProvider.overrideWithValue(
            SegmentationService({
              '神': const DictionaryEntry(
                term: '神',
                reading: 'shen2',
                glosses: ['God'],
              ),
            }),
          ),
        ],
        child: MaterialApp(theme: buildTheme(AppThemeMode.light), home: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'iOS Listen uses an inline title and separates listening controls',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final service = _Speech();
      addTearDown(service.bus.close);
      await mount(tester, service);
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.byType(CupertinoSliverNavigationBar), findsNothing);
      expect(find.byTooltip('Transcript settings'), findsOneWidget);
      expect(find.byTooltip('Saved transcripts'), findsOneWidget);
      await tester.tap(find.text('Start listening'));
      await tester.pumpAndSettle();
      final pause = find.widgetWithText(SkinButton, 'Pause listening');
      final stop = find.widgetWithText(SkinButton, 'Stop and save');
      expect(
        tester.getTopLeft(stop).dy - tester.getBottomLeft(pause).dy,
        greaterThanOrEqualTo(12),
      );
      await tester.tap(find.text('Pause listening'));
      await tester.pumpAndSettle();
      expect(find.text('Resume listening'), findsOneWidget);
      await tester.tap(find.text('Stop and save'));
      await tester.pumpAndSettle();
      expect(service.stops, 1);
    },
  );

  testWidgets('preparing shows Stop without an empty pause button gap', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final service = _Speech();
    addTearDown(service.bus.close);
    await mount(tester, service);
    service.status = 'preparing';
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ListenScreen)),
    );
    await container.read(transcriptionProvider.notifier).refresh();
    await tester.pump();
    expect(find.text('Pause listening'), findsNothing);
    expect(find.text('Resume listening'), findsNothing);
    final stop = find.widgetWithText(SkinButton, 'Stop and save');
    expect(stop, findsOneWidget);
    final controls = tester.widget<Column>(
      find.ancestor(of: stop, matching: find.byType(Column)).first,
    );
    final preceding =
        controls.children[controls.children.indexOf(tester.widget(stop)) - 1]
            as SizedBox;
    expect(preceding.height, 10);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'saved transcript retries only on request and preserves recording',
    (tester) async {
      final service = _Speech();
      addTearDown(service.bus.close);
      await service.startSession('zh-CN');
      service.speech('one', '神', finalText: true);
      service.failRead = true;
      await mount(
        tester,
        service,
        child: const SavedTranscriptScreen(sessionId: 'session'),
      );
      expect(find.text('Unable to load this transcript.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(service.reads, 1);
      service.failRead = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(service.readIds, ['session', 'session']);
      expect(find.byType(TappableChineseText), findsOneWidget);
      expect(service.status, 'recording');
      expect(service.session!['id'], 'session');
      expect(service.starts, 1);
      expect(service.stops, 0);
    },
  );

  testWidgets('language setup shows failure, retry, downloading and ready', (
    tester,
  ) async {
    const channel = MethodChannel('acquiro/translation');
    var prepares = 0;
    final download = Completer<void>();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'resourceStatus') return 'downloadRequired';
      if (call.method == 'prepare') {
        prepares++;
        if (prepares == 1) throw PlatformException(code: 'translation_failed');
        await download.future;
      }
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final service = _Speech();
    addTearDown(service.bus.close);
    await mount(
      tester,
      service,
      child: const Scaffold(body: TranscriptSettingsSheet()),
    );
    expect(find.text('Chinese–English download required.'), findsOneWidget);
    await tester.ensureVisible(find.text('Download Chinese–English'));
    await tester.tap(find.text('Download Chinese–English'));
    await tester.pumpAndSettle();
    expect(
      find.text('Language setup failed. Check your connection and retry.'),
      findsOneWidget,
    );
    expect(prepares, 1);
    await tester.tap(find.text('Retry setup'));
    await tester.pump();
    expect(find.text('Preparing / downloading…'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Preparing / downloading…'),
          )
          .onPressed,
      isNull,
    );
    download.complete();
    await tester.pumpAndSettle();
    expect(find.text('Chinese–English ready offline.'), findsOneWidget);
    expect(find.text('Download Chinese–English'), findsNothing);
    expect(service.starts, 0);
    expect(service.stops, 0);
  });

  testWidgets(
    'installed language resources are ready without another download',
    (tester) async {
      const channel = MethodChannel('acquiro/translation');
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call.method);
        return 'ready';
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final service = _Speech();
      addTearDown(service.bus.close);
      await mount(
        tester,
        service,
        child: const Scaffold(body: TranscriptSettingsSheet()),
      );
      expect(find.text('Chinese–English ready offline.'), findsOneWidget);
      expect(find.text('Download Chinese–English'), findsNothing);
      expect(calls, ['resourceStatus']);
    },
  );

  testWidgets('history retry retains existing saved text', (tester) async {
    final service = _Speech();
    addTearDown(service.bus.close);
    await service.startSession('zh-CN');
    service.speech('one', '神', finalText: true);
    await service.stopSession();
    await mount(tester, service, child: const TranscriptHistoryScreen());
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TranscriptHistoryScreen)),
    );
    service.failHistory = true;
    await container.read(transcriptionProvider.notifier).refresh();
    await tester.pumpAndSettle();
    expect(find.text('Sermon'), findsOneWidget);
    expect(find.text('Unable to load saved transcripts.'), findsOneWidget);
    service.failHistory = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to load saved transcripts.'), findsNothing);
    expect(
      container.read(transcriptionProvider).sessions.single.plainText,
      '神',
    );
    expect(service.starts, 1);
    expect(service.stops, 1);
  });

  testWidgets('unsupported devices explain availability and disable starting', (
    tester,
  ) async {
    final service = _Speech(supported: false);
    addTearDown(service.bus.close);
    await mount(tester, service);
    expect(find.text('Requires a supported iPhone.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start listening'),
          )
          .onPressed,
      isNull,
    );
    expect(service.starts, 0);
  });

  testWidgets('pause and resume retain the live session and displayed text', (
    tester,
  ) async {
    final service = _Speech();
    addTearDown(service.bus.close);
    await mount(tester, service);
    await tester.tap(find.text('Start listening'));
    await tester.pumpAndSettle();
    service.speech('one', '神爱世人。', finalText: true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause listening'));
    await tester.pumpAndSettle();
    expect(find.text('Resume listening'), findsOneWidget);
    expect(find.text('Paused · microphone off'), findsOneWidget);
    expect(find.byType(TappableChineseText), findsOneWidget);
    expect(service.starts, 1);
    expect(service.stops, 0);
    await tester.tap(find.text('Resume listening'));
    await tester.pumpAndSettle();
    expect(find.text('Pause listening'), findsOneWidget);
    expect(service.session!['id'], 'session');
    await tester.tap(find.text('Pause listening'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stop and save'));
    await tester.pumpAndSettle();
    expect(service.stops, 1);
  });

  testWidgets('partial text has lookup and updates while recording continues', (
    tester,
  ) async {
    final service = _Speech();
    addTearDown(service.bus.close);
    await mount(tester, service);
    await tester.tap(find.text('Start listening'));
    await tester.pumpAndSettle();
    expect(service.starts, 1);
    expect(find.text('Stop and save'), findsOneWidget);
    service.speech('one', '神', finalText: false);
    await tester.pumpAndSettle();
    expect(find.byType(TappableChineseText), findsOneWidget);
    await tester.tap(find.text('神'));
    await tester.pumpAndSettle();
    expect(find.text('Return to live'), findsOneWidget);
    service.speech('one', '神爱', finalText: false);
    await tester.pumpAndSettle();
    final partial = tester.widget<TappableChineseText>(
      find.byType(TappableChineseText),
    );
    expect(partial.verseContext, '神爱');
    expect(partial.segments.map((word) => word.text).join(), '神爱');
    expect(service.stops, 0);
    service.speech('one', '神', finalText: true);
    await tester.pumpAndSettle();
    final passage = tester.widget<TappableChineseText>(
      find.byType(TappableChineseText),
    );
    expect(passage.sourceId, 'session/one');
    expect(passage.verseContext, '神');
    expect(passage.bookAbbr, isEmpty);
    expect(find.text('Return to live · 1 new'), findsOneWidget);
    expect(service.stops, 0);
    await tester.tap(find.byIcon(CupertinoIcons.xmark).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Return to live · 1 new'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Return to live'), findsNothing);
    await tester.tap(find.text('Stop and save'));
    await tester.pumpAndSettle();
    expect(service.stops, 1);
    expect(find.text('New session'), findsOneWidget);
    expect(find.byType(TappableChineseText), findsOneWidget);
  });

  testWidgets('saved transcript history retains stopped sessions', (
    tester,
  ) async {
    final service = _Speech();
    addTearDown(service.bus.close);
    await service.startSession('zh-CN');
    service.speech('one', '神', finalText: true);
    await service.stopSession();
    await mount(tester, service, child: const TranscriptHistoryScreen());
    expect(find.text('Sermon'), findsOneWidget);
    expect(find.textContaining('1 passages'), findsOneWidget);
  });
  testWidgets('transcript controls are independent and show smaller English', (
    tester,
  ) async {
    final service = _Speech();
    addTearDown(service.bus.close);
    const channel = MethodChannel('acquiro/translation');
    final requests = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'translate') {
        requests.add((call.arguments as Map)['text'] as String);
        return 'God';
      }
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await mount(tester, service);
    await tester.tap(find.text('Start listening'));
    await tester.pumpAndSettle();
    service.speech('one', '神', finalText: true);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Transcript settings'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ListenScreen)),
    );
    await tester.tap(find.text('Pinyin'));
    await tester.tap(find.text('Tone colouring'));
    await tester.tap(find.byTooltip('Increase Chinese font size'));
    await tester.tap(find.text('English translation'));
    await tester.pumpAndSettle();
    expect(container.read(showPinyinProvider), false);
    expect(container.read(toneColoringProvider), false);
    expect(container.read(fontSizeProvider), 20);
    expect(container.read(transcriptFontSizeProvider), 22);
    expect(container.read(transcriptEnglishFontSizeProvider), 16);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    final chinese = tester.widget<TappableChineseText>(
      find.byType(TappableChineseText),
    );
    expect(chinese.showPinyin, true);
    expect(chinese.toneColoring, true);
    expect(chinese.fontSize, 22);
    expect(tester.widget<Text>(find.text('God')).style!.fontSize, 16);
    expect(requests, ['神']);
    expect(service.stops, 0);
  });
}
