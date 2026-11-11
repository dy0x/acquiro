class TranscriptSegment {
  final String id;
  final String text;
  final int startMs;
  final int endMs;
  final bool isFinal;

  const TranscriptSegment({
    required this.id,
    required this.text,
    required this.startMs,
    required this.endMs,
    required this.isFinal,
  });

  factory TranscriptSegment.fromMap(Map<dynamic, dynamic> map) =>
      TranscriptSegment(
        id: map['id'] as String,
        text: map['text'] as String,
        startMs: (map['startMs'] as num).toInt(),
        endMs: (map['endMs'] as num).toInt(),
        isFinal: map['isFinal'] as bool,
      );
}

class TranscriptSession {
  final String id;
  final String title;
  final String locale;
  final DateTime startedAt;
  final DateTime? endedAt;
  final List<TranscriptSegment> segments;
  final bool interrupted;

  const TranscriptSession({
    required this.id,
    required this.title,
    required this.locale,
    required this.startedAt,
    this.endedAt,
    this.segments = const [],
    this.interrupted = false,
  });

  factory TranscriptSession.fromMap(Map<dynamic, dynamic> map) =>
      TranscriptSession(
        id: map['id'] as String,
        title: map['title'] as String,
        locale: map['locale'] as String,
        startedAt: DateTime.parse(map['startedAt'] as String),
        endedAt: map['endedAt'] == null
            ? null
            : DateTime.parse(map['endedAt'] as String),
        segments: (map['segments'] as List<dynamic>? ?? const [])
            .map((item) => TranscriptSegment.fromMap(item as Map))
            .toList(growable: false),
        interrupted: map['interrupted'] as bool? ?? false,
      );

  String get plainText => segments
      .where((segment) => segment.isFinal)
      .map((segment) => segment.text)
      .join('\n');

  TranscriptSession withSegment(TranscriptSegment segment) {
    final updated = [...segments];
    final index = updated.indexWhere((item) => item.id == segment.id);
    if (index >= 0) {
      if (updated[index].isFinal) return this;
      updated[index] = segment;
    } else {
      updated.add(segment);
    }
    updated.sort((a, b) => a.startMs.compareTo(b.startMs));
    return TranscriptSession(
      id: id,
      title: title,
      locale: locale,
      startedAt: startedAt,
      endedAt: endedAt,
      segments: List.unmodifiable(updated),
      interrupted: interrupted,
    );
  }
}

class TranscriptionLocale {
  final String id;
  final String name;

  const TranscriptionLocale({required this.id, required this.name});

  factory TranscriptionLocale.fromMap(Map<dynamic, dynamic> map) =>
      TranscriptionLocale(id: map['id'] as String, name: map['name'] as String);

  bool get isMandarin => id.replaceAll('_', '-').toLowerCase().startsWith('zh');
}

class TranscriptionCapabilities {
  final bool supported;
  final String? reason;
  final List<TranscriptionLocale> locales;

  const TranscriptionCapabilities({
    required this.supported,
    this.reason,
    this.locales = const [],
  });

  factory TranscriptionCapabilities.fromMap(Map<dynamic, dynamic> map) =>
      TranscriptionCapabilities(
        supported: map['supported'] as bool,
        reason: map['reason'] as String?,
        locales: (map['locales'] as List<dynamic>? ?? const [])
            .map((item) => TranscriptionLocale.fromMap(item as Map))
            .toList(growable: false),
      );
}

enum TranscriptionStatus {
  idle,
  preparing,
  recording,
  paused,
  interrupted,
  stopping,
  completed,
  failed;

  bool get isActive => switch (this) {
    preparing || recording || paused || interrupted || stopping => true,
    _ => false,
  };

  String get label => switch (this) {
    idle => 'Ready to listen',
    preparing => 'Preparing Chinese transcription',
    recording => 'Listening',
    paused => 'Paused · microphone off',
    interrupted => 'Recording interrupted',
    stopping => 'Saving transcript',
    completed => 'Transcript saved',
    failed => 'Recording stopped',
  };
}
