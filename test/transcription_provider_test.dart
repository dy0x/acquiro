import 'dart:async';

import 'package:acquiro/data/transcription_provider.dart';
import 'package:acquiro/models/transcript.dart';
import 'package:acquiro/services/transcription_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> sessionMap() => {
  'id': 'session-one',
  'title': 'Sermon',
  'locale': 'zh-CN',
  'startedAt': '2026-10-03T00:00:00Z',
  'segments': <Map<String, dynamic>>[],
};

class FakeTranscriptionService implements TranscriptionService {
  final stream = StreamController<Map<dynamic, dynamic>>.broadcast(sync: true);
  Completer<List<TranscriptSession>>? pendingHistory;
  bool supported = true;
  bool failStart = false;
  int snapshotCalls = 0;
  int prepareCalls = 0;
  Map<dynamic, dynamic> snapshot = {'state': 'idle', 'session': null};
  List<TranscriptSession> saved = [];

  @override
  Stream<Map<dynamic, dynamic>> get events => stream.stream;

  @override
  Future<TranscriptionCapabilities> capabilities() async =>
      TranscriptionCapabilities(supported: supported);

  @override
  Future<void> prepareLocale(String locale) async {
    prepareCalls++;
  }

  @override
  Future<Map<dynamic, dynamic>> startSession(String locale) async {
    if (failStart) {
      throw PlatformException(code: 'microphone', message: 'Microphone denied');
    }
    snapshot = {'state': 'recording', 'session': sessionMap()};
    return snapshot;
  }

  @override
  Future<Map<dynamic, dynamic>> pauseSession() async {
    snapshot = {...snapshot, 'state': 'paused'};
    return snapshot;
  }

  @override
  Future<Map<dynamic, dynamic>> resumeSession() async {
    snapshot = {...snapshot, 'state': 'recording'};
    return snapshot;
  }

  @override
  Future<Map<dynamic, dynamic>> stopSession() async {
    snapshot = {...snapshot, 'state': 'completed'};
    saved = [TranscriptSession.fromMap(snapshot['session'] as Map)];
    return snapshot;
  }

  @override
  Future<Map<dynamic, dynamic>> getSnapshot() async {
    snapshotCalls++;
    return snapshot;
  }

  @override
  Future<List<TranscriptSession>> listSessions() async =>
      pendingHistory == null ? saved : await pendingHistory!.future;

  @override
  Future<TranscriptSession?> readSession(String id) async =>
      saved.where((session) => session.id == id).firstOrNull;

  @override
  Future<void> deleteSession(String id) async {
    saved = saved.where((session) => session.id != id).toList();
  }
}

void main() {
  late FakeTranscriptionService service;
  late TranscriptionController controller;

  setUp(() {
    service = FakeTranscriptionService();
    controller = TranscriptionController(service);
  });

  tearDown(() async {
    controller.dispose();
    await service.stream.close();
  });

  test(
    'start and stop preserve the session and refresh saved history',
    () async {
      await controller.initialize();
      expect(controller.state.loading, isFalse);
      await controller.start('zh-CN');
      expect(service.prepareCalls, 1);
      expect(controller.state.status, TranscriptionStatus.recording);
      expect(controller.state.busy, isFalse);
      expect(controller.state.session?.id, 'session-one');
      await controller.start('zh-CN');
      expect(service.prepareCalls, 1);
      await controller.stop();
      expect(controller.state.status, TranscriptionStatus.completed);
      expect(controller.state.session?.id, 'session-one');
      expect(controller.state.sessions.single.id, 'session-one');
      expect(controller.state.busy, isFalse);
    },
  );

  test(
    'pause and resume preserve text and session, and paused sessions can stop',
    () async {
      await controller.initialize();
      await controller.start('zh-CN');
      final session = sessionMap();
      session['segments'] = [
        {
          'id': 'one',
          'text': '你好',
          'startMs': 0,
          'endMs': 1000,
          'isFinal': true,
        },
      ];
      service.snapshot = {'state': 'recording', 'session': session};
      await controller.pause();
      expect(controller.state.status, TranscriptionStatus.paused);
      expect(controller.state.status.isActive, isTrue);
      expect(controller.state.session!.plainText, '你好');
      await controller.resume();
      expect(controller.state.status, TranscriptionStatus.recording);
      expect(controller.state.session!.id, 'session-one');
      expect(controller.state.session!.plainText, '你好');
      await controller.pause();
      await controller.stop();
      expect(controller.state.status, TranscriptionStatus.completed);
      expect(controller.state.sessions.single.plainText, '你好');
    },
  );

  test(
    'provisional updates replace a segment and finalized text stays stable',
    () async {
      await controller.initialize();
      await controller.start('zh-CN');
      void emit(String text, bool isFinal, {String sessionId = 'session-one'}) {
        service.stream.add({
          'type': 'segment',
          'sessionId': sessionId,
          'segment': {
            'id': 'segment-one',
            'text': text,
            'startMs': 0,
            'endMs': 1000,
            'isFinal': isFinal,
          },
        });
      }

      emit('神爱', false);
      expect(controller.state.session!.plainText, isEmpty);
      emit('神爱世人', false);
      expect(controller.state.session!.segments.single.text, '神爱世人');
      emit('神爱世人', true);
      expect(controller.state.session!.plainText, '神爱世人');
      emit('错误更新', false);
      expect(controller.state.session!.segments.single.text, '神爱世人');
      emit('另一个会话', true, sessionId: 'session-two');
      expect(controller.state.session!.segments.single.text, '神爱世人');
    },
  );

  test(
    'failed start restores native snapshot and surfaces the failure',
    () async {
      await controller.initialize();
      service.failStart = true;
      await controller.start('zh-CN');
      expect(service.snapshotCalls, 2);
      expect(controller.state.status, TranscriptionStatus.idle);
      expect(controller.state.error, 'Microphone denied');
      expect(controller.state.busy, isFalse);
      expect(controller.state.session, isNull);
    },
  );

  test(
    'history loaded before deletion cannot restore the deleted session',
    () async {
      await controller.initialize();
      await controller.start('zh-CN');
      await controller.stop();
      final oldHistory = List<TranscriptSession>.of(service.saved);
      final pending = Completer<List<TranscriptSession>>();
      service.pendingHistory = pending;
      final refresh = controller.refresh();
      await Future<void>.delayed(Duration.zero);
      await controller.deleteSession('session-one');
      expect(controller.state.sessions, isEmpty);
      pending.complete(oldHistory);
      await refresh;
      expect(controller.state.sessions, isEmpty);
    },
  );

  test('unsupported devices never subscribe or prepare recording', () async {
    service.supported = false;
    await controller.initialize();
    await controller.start('zh-CN');
    expect(controller.state.loading, isFalse);
    expect(controller.state.capabilities!.supported, isFalse);
    expect(service.snapshotCalls, 0);
    expect(service.prepareCalls, 0);
    expect(service.stream.hasListener, isFalse);
  });

  test('stale snapshots cannot overwrite newer transcript events', () async {
    await controller.initialize();
    await controller.start('zh-CN');
    service.stream.add({
      'type': 'segment',
      'sequence': 2,
      'sessionId': 'session-one',
      'segment': {
        'id': 'segment-one',
        'text': '神爱世人',
        'startMs': 0,
        'endMs': 1000,
        'isFinal': false,
      },
    });
    service.stream.add({
      'type': 'snapshot',
      'sequence': 1,
      'state': 'recording',
      'session': sessionMap(),
    });
    expect(controller.state.session!.segments.single.text, '神爱世人');
    final replacement = sessionMap();
    replacement['segments'] = [
      {
        'id': 'segment-final',
        'text': '神爱我们',
        'startMs': 0,
        'endMs': 1000,
        'isFinal': true,
      },
    ];
    service.stream.add({
      'type': 'snapshot',
      'sequence': 3,
      'state': 'recording',
      'session': replacement,
    });
    expect(controller.state.session!.segments.single.id, 'segment-final');
    expect(controller.state.session!.plainText, '神爱我们');
  });
}
