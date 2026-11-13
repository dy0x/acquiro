import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/transcript.dart';
import '../services/transcription_service.dart';

final transcriptionServiceProvider = Provider<TranscriptionService>(
  (ref) => AppleTranscriptionService(),
);

final transcriptionProvider =
    StateNotifierProvider<TranscriptionController, TranscriptionState>((ref) {
      final controller = TranscriptionController(
        ref.watch(transcriptionServiceProvider),
      );
      unawaited(controller.initialize());
      return controller;
    });

class TranscriptionState {
  final TranscriptionCapabilities? capabilities;
  final TranscriptionStatus status;
  final TranscriptSession? session;
  final List<TranscriptSession> sessions;
  final bool loading;
  final bool busy;
  final String? error;
  final double? progress;

  const TranscriptionState({
    this.capabilities,
    this.status = TranscriptionStatus.idle,
    this.session,
    this.sessions = const [],
    this.loading = true,
    this.busy = false,
    this.error,
    this.progress,
  });

  TranscriptionState copyWith({
    TranscriptionCapabilities? capabilities,
    TranscriptionStatus? status,
    TranscriptSession? session,
    List<TranscriptSession>? sessions,
    bool? loading,
    bool? busy,
    String? error,
    double? progress,
    bool clearError = false,
    bool clearSession = false,
    bool clearProgress = false,
  }) => TranscriptionState(
    capabilities: capabilities ?? this.capabilities,
    status: status ?? this.status,
    session: clearSession ? null : session ?? this.session,
    sessions: sessions ?? this.sessions,
    loading: loading ?? this.loading,
    busy: busy ?? this.busy,
    error: clearError ? null : error ?? this.error,
    progress: clearProgress ? null : progress ?? this.progress,
  );
}

class TranscriptionController extends StateNotifier<TranscriptionState> {
  final TranscriptionService _service;
  StreamSubscription<Map<dynamic, dynamic>>? _subscription;
  int _lastSequence = -1;
  int _historyRevision = 0;

  TranscriptionController(this._service) : super(const TranscriptionState());

  Future<void> initialize() async {
    if (_subscription != null) return;
    try {
      final capabilities = await _service.capabilities();
      if (!mounted) return;
      state = state.copyWith(capabilities: capabilities, loading: false);
      if (!capabilities.supported) return;
      _subscription = _service.events.listen(
        _onEvent,
        onError: (Object error) {
          if (mounted) state = state.copyWith(error: _message(error));
        },
      );
      await refresh();
    } catch (error) {
      if (mounted) {
        state = state.copyWith(loading: false, error: _message(error));
      }
    }
  }

  Future<void> refresh() async {
    if (state.capabilities?.supported != true) return;
    try {
      final snapshot = await _service.getSnapshot();
      if (!mounted) return;
      _applySnapshot(snapshot);
      await _reloadHistory();
      if (mounted) state = state.copyWith(loading: false);
    } catch (error) {
      if (mounted) {
        state = state.copyWith(loading: false, error: _message(error));
      }
    }
  }

  Future<void> start(String locale) async {
    if (state.busy ||
        state.status.isActive ||
        state.capabilities?.supported != true) {
      return;
    }
    state = state.copyWith(
      status: TranscriptionStatus.preparing,
      busy: true,
      clearError: true,
      clearProgress: true,
      clearSession: true,
    );
    try {
      await _service.prepareLocale(locale);
      if (!mounted) return;
      final snapshot = await _service.startSession(locale);
      if (mounted) _applySnapshot(snapshot);
    } catch (error) {
      if (mounted) {
        await refresh();
        if (mounted) {
          state = state.copyWith(
            status: state.status == TranscriptionStatus.preparing
                ? TranscriptionStatus.failed
                : state.status,
            error: _message(error),
          );
        }
      }
    } finally {
      if (mounted) state = state.copyWith(busy: false, clearProgress: true);
    }
  }

  Future<void> pause() => _setPaused(true);

  Future<void> resume() => _setPaused(false);

  Future<void> _setPaused(bool paused) async {
    if (state.busy ||
        state.status !=
            (paused
                ? TranscriptionStatus.recording
                : TranscriptionStatus.paused)) {
      return;
    }
    state = state.copyWith(busy: true, clearError: true);
    try {
      final snapshot = await (paused
          ? _service.pauseSession()
          : _service.resumeSession());
      if (mounted) _applySnapshot(snapshot);
    } catch (error) {
      await refresh();
      if (mounted) state = state.copyWith(error: _message(error));
    } finally {
      if (mounted) state = state.copyWith(busy: false);
    }
  }

  Future<void> stop() async {
    if (state.busy || !state.status.isActive) return;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final snapshot = await _service.stopSession();
      if (!mounted) return;
      _applySnapshot(snapshot);
      await refresh();
    } catch (error) {
      await refresh();
      if (mounted) state = state.copyWith(error: _message(error));
    } finally {
      if (mounted) state = state.copyWith(busy: false);
    }
  }

  Future<TranscriptSession?> readSession(String id) => _service.readSession(id);

  Future<void> deleteSession(String id) async {
    if (state.status.isActive && state.session?.id == id) return;
    await _service.deleteSession(id);
    if (!mounted) return;
    _historyRevision++;
    state = state.copyWith(
      sessions: state.sessions.where((session) => session.id != id).toList(),
      clearSession: state.session?.id == id,
    );
  }

  void _onEvent(Map<dynamic, dynamic> event) {
    if (!mounted) return;
    switch (event['type']) {
      case 'snapshot':
        _applySnapshot(event);
        if (state.status == TranscriptionStatus.completed ||
            state.status == TranscriptionStatus.failed) {
          unawaited(_reloadHistory());
        }
      case 'segment':
        if (event['sessionId'] != state.session?.id) return;
        if (!_acceptSequence(event)) return;
        final segment = TranscriptSegment.fromMap(event['segment'] as Map);
        state = state.copyWith(session: state.session!.withSegment(segment));
      case 'progress':
        state = state.copyWith(progress: (event['progress'] as num).toDouble());
    }
  }

  Future<void> _reloadHistory() async {
    final revision = ++_historyRevision;
    try {
      final sessions = await _service.listSessions();
      if (mounted && revision == _historyRevision) {
        state = state.copyWith(sessions: sessions);
      }
    } catch (error) {
      if (mounted) state = state.copyWith(error: _message(error));
    }
  }

  void _applySnapshot(Map<dynamic, dynamic> snapshot) {
    if (!_acceptSequence(snapshot)) return;
    final status = TranscriptionStatus.values.firstWhere(
      (value) => value.name == snapshot['state'],
      orElse: () => TranscriptionStatus.failed,
    );
    state = state.copyWith(
      status: status,
      session: snapshot['session'] == null
          ? null
          : TranscriptSession.fromMap(snapshot['session'] as Map),
      clearSession: snapshot['session'] == null,
      error: snapshot['error'] as String?,
      clearError: snapshot['error'] == null,
    );
  }

  bool _acceptSequence(Map<dynamic, dynamic> event) {
    final sequence = event['sequence'];
    if (sequence is! num) return true;
    if (sequence.toInt() < _lastSequence) return false;
    _lastSequence = sequence.toInt();
    return true;
  }

  String _message(Object error) => error is PlatformException
      ? error.message ?? 'Transcription is unavailable. Try again.'
      : 'Unable to update transcription. Try again.';

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
