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
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Speech implements TranscriptionService {
  final bus = StreamController<Map<dynamic, dynamic>>.broadcast();
  final bool supported;
  int starts = 0;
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
  Future<Map<dynamic, dynamic>> stopSession() async {
    stops++;
    status = 'completed';
    return snapshot;
  }

  @override
  Future<Map<dynamic, dynamic>> getSnapshot() async => snapshot;
  @override
  Future<List<TranscriptSession>> listSessions() async =>
      session == null ? [] : [TranscriptSession.fromMap(session!)];
  @override
  Future<TranscriptSession?> readSession(String id) async =>
      session == null ? null : TranscriptSession.fromMap(session!);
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

  testWidgets(
    'only final text has lookup; following can pause while recording continues',
    (tester) async {
      final service = _Speech();
      addTearDown(service.bus.close);
      await mount(tester, service);
      await tester.tap(find.text('Start listening'));
      await tester.pumpAndSettle();
      expect(service.starts, 1);
      expect(find.text('Stop and save'), findsOneWidget);
      service.speech('one', '神', finalText: false);
      await tester.pumpAndSettle();
      expect(find.byType(TappableChineseText), findsNothing);
      await tester.tap(find.text('神'));
      await tester.pumpAndSettle();
      expect(find.text('Return to live'), findsOneWidget);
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
      await tester.tap(find.text('Return to live · 1 new'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Return to live'), findsNothing);
      await tester.tap(find.text('Stop and save'));
      await tester.pumpAndSettle();
      expect(service.stops, 1);
      expect(find.text('New session'), findsOneWidget);
      expect(find.byType(TappableChineseText), findsOneWidget);
    },
  );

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
}
