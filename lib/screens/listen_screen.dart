import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/definition_panel_controller.dart';
import '../data/dictionary_repository.dart';
import '../data/preferences.dart';
import '../data/transcription_provider.dart';
import '../data/transcript_translation_provider.dart';
import '../models/language.dart';
import '../models/transcript.dart';
import '../services/glass_presenter.dart';
import '../services/segmentation_service.dart';
import '../services/transcript_chunks.dart';
import '../theme/app_theme.dart';
import '../widgets/native_menu_button.dart';
import '../widgets/platform_skin.dart';
import '../widgets/tappable_chinese_text.dart';
import '../widgets/transcript_settings_sheet.dart';

class ListenScreen extends ConsumerStatefulWidget {
  const ListenScreen({super.key});

  @override
  ConsumerState<ListenScreen> createState() => _ListenScreenState();
}

class _ListenScreenState extends ConsumerState<ListenScreen> {
  String? _locale;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(transcriptionProvider);
    final colors = AppColors.of(context);
    final locales =
        state.capabilities?.locales
            .where((locale) => locale.isMandarin)
            .toList() ??
        const [];
    final selectedLocale = locales.any((locale) => locale.id == _locale)
        ? _locale!
        : locales.isEmpty
        ? null
        : locales
              .firstWhere(
                (locale) => locale.id.toUpperCase().contains('CN'),
                orElse: () => locales.first,
              )
              .id;
    final session = state.session;

    return LayoutBuilder(
      builder: (context, constraints) => SkinPage(
        title: 'Listen',
        actions: [
          IconButton(
            tooltip: 'Transcript settings',
            onPressed: () => showTranscriptSettingsSheet(
              context,
              locale: session?.locale ?? selectedLocale ?? 'zh-CN',
            ),
            icon: const Icon(CupertinoIcons.slider_horizontal_3),
          ),
          IconButton(
            tooltip: 'Saved transcripts',
            onPressed: () => context.push('/listen/sessions'),
            icon: const Icon(CupertinoIcons.clock),
          ),
        ],
        children: [
          SizedBox(
            height:
                (constraints.maxHeight -
                        MediaQuery.paddingOf(context).top -
                        (defaultTargetPlatform == TargetPlatform.iOS
                            ? 96
                            : kToolbarHeight))
                    .clamp(0.0, double.infinity),
            child: Column(
              children: [
                if (state.error != null)
                  _Notice(
                    text: state.error!,
                    icon: CupertinoIcons.info_circle,
                    onRetry: state.busy
                        ? null
                        : () {
                            final controller = ref.read(
                              transcriptionProvider.notifier,
                            );
                            if (state.capabilities == null) {
                              controller.initialize();
                            } else {
                              controller.refresh();
                            }
                          },
                  ),
                Expanded(
                  child: state.loading
                      ? const Center(child: SkinSpinner())
                      : session != null
                      ? TranscriptView(
                          key: ValueKey(session.id),
                          session: session,
                          live: state.status.isActive,
                        )
                      : _ListenWelcome(
                          reason: state.capabilities?.supported != true
                              ? state.capabilities?.reason
                              : locales.isEmpty
                              ? 'Mandarin transcription is not available on this device.'
                              : null,
                        ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: colors.border)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state.status.isActive) ...[
                        Text(
                          state.status.label,
                          style: TextStyle(color: colors.muted, fontSize: 13),
                        ),
                        if (state.status == TranscriptionStatus.preparing) ...[
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: state.progress == 0 ? null : state.progress,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'The Chinese model may need to download before your first session.',
                            style: TextStyle(color: colors.muted, fontSize: 12),
                          ),
                        ],
                        const SizedBox(height: 10),
                        if (state.status == TranscriptionStatus.recording ||
                            state.status == TranscriptionStatus.paused)
                          SkinButton(
                            style: SkinButtonStyle.tinted,
                            onPressed: state.busy
                                ? null
                                : () {
                                    final controller = ref.read(
                                      transcriptionProvider.notifier,
                                    );
                                    if (state.status ==
                                        TranscriptionStatus.paused) {
                                      controller.resume();
                                    } else {
                                      controller.pause();
                                    }
                                  },
                            icon: state.status == TranscriptionStatus.paused
                                ? CupertinoIcons.mic
                                : CupertinoIcons.pause_fill,
                            child: Text(
                              state.status == TranscriptionStatus.paused
                                  ? 'Resume listening'
                                  : 'Pause listening',
                            ),
                          ),
                        SkinButton(
                          onPressed: state.busy
                              ? null
                              : ref.read(transcriptionProvider.notifier).stop,
                          icon: CupertinoIcons.stop_fill,
                          child: const Text('Stop and save'),
                        ),
                      ] else ...[
                        if (selectedLocale != null)
                          NativeMenuButton(
                            label: 'Spoken Chinese',
                            selected: selectedLocale,
                            enabled: !state.busy,
                            items: [
                              for (final locale in locales)
                                NativeMenuItem(locale.id, locale.name),
                            ],
                            onSelected: (locale) =>
                                setState(() => _locale = locale),
                          ),
                        const SizedBox(height: 12),
                        SkinButton(
                          onPressed: selectedLocale == null || state.busy
                              ? null
                              : () => ref
                                    .read(transcriptionProvider.notifier)
                                    .start(selectedLocale),
                          icon: CupertinoIcons.mic,
                          child: Text(
                            session == null ? 'Start listening' : 'New session',
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Transcription stays on your iPhone. Audio is not saved.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.muted, fontSize: 12),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ListenWelcome extends StatelessWidget {
  final String? reason;
  const _ListenWelcome({this.reason});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.ear, size: 42, color: colors.muted),
            const SizedBox(height: 20),
            Text(
              'Follow along in Chinese',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, color: colors.text),
            ),
            const SizedBox(height: 12),
            Text(
              reason ??
                  'Listen to a lecture or sermon, tap or hold a word to look it up as you listen. '
                      'You can switch to Bible while listening continues.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.6, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class TranscriptView extends ConsumerStatefulWidget {
  final TranscriptSession session;
  final bool live;
  const TranscriptView({super.key, required this.session, this.live = false});

  @override
  ConsumerState<TranscriptView> createState() => _TranscriptViewState();
}

class _TranscriptViewState extends ConsumerState<TranscriptView> {
  final _scroll = ScrollController();
  final _segments = <String, (String, List<Segment>)>{};
  SegmentationService? _segmentationService;
  bool _following = true;
  bool _scrollScheduled = false;
  int _countAtPause = 0;

  int get _finalCount =>
      widget.session.segments.where((segment) => segment.isFinal).length;

  @override
  void didUpdateWidget(TranscriptView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.live &&
        _following &&
        oldWidget.session.segments != widget.session.segments) {
      _followLatest();
    }
  }

  void _pauseFollowing() {
    if (!widget.live || !_following) return;
    setState(() {
      _following = false;
      _countAtPause = _finalCount;
    });
  }

  void _followLatest() {
    if (_scrollScheduled) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (!mounted || !_following || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  List<Segment> _words(TranscriptSegment segment, SegmentationService service) {
    if (_segmentationService != service) {
      _segments.clear();
      _segmentationService = service;
    }
    final cached = _segments[segment.id];
    if (cached != null && cached.$1 == segment.text) return cached.$2;
    final words = service.segment(segment.text);
    _segments[segment.id] = (segment.text, words);
    return words;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final service = ref.watch(segmentationServiceProvider);
    final dictionary = ref.watch(dictionaryRepositoryProvider);
    final fontSize = ref.watch(transcriptFontSizeProvider);
    final fontFamily = ref.watch(fontStyleProvider) == ReaderFontStyle.serif
        ? 'NotoSerifSC'
        : 'NotoSansSC';
    ref.listen(definitionPanelControllerProvider, (previous, next) {
      if (next.isPanelOpen) _pauseFollowing();
    });
    if (widget.live && _following) _followLatest();
    final segments = transcriptChunks(widget.session.segments);
    return Column(
      children: [
        if (widget.session.interrupted)
          const _Notice(
            text: 'This session was interrupted. Some speech may be missing.',
            icon: CupertinoIcons.pause_circle,
          ),
        if (dictionary.hasError)
          const _Notice(
            text: 'Dictionary unavailable. You can still read the transcript.',
            icon: CupertinoIcons.info_circle,
          ),
        Expanded(
          child: segments.isEmpty
              ? Center(
                  child: Text(
                    widget.live
                        ? 'Listening for Chinese speech…'
                        : 'No speech was transcribed.',
                    style: TextStyle(color: colors.muted),
                  ),
                )
              : Listener(
                  onPointerDown: (_) => _pauseFollowing(),
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                    itemCount: segments.length,
                    itemBuilder: (context, index) {
                      final segment = segments[index];
                      return Padding(
                        key: ValueKey(segment.id),
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _timestamp(segment.startMs),
                              style: TextStyle(
                                color: colors.muted,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (service != null)
                              TappableChineseText(
                                segments: _words(segment, service),
                                showPinyin: ref.watch(
                                  transcriptShowPinyinProvider,
                                ),
                                toneColoring: ref.watch(
                                  transcriptToneColoringProvider,
                                ),
                                colors: colors,
                                fontSize: fontSize,
                                fontFamily: fontFamily,
                                onTap: _pauseFollowing,
                                verseContext: segment.text,
                                sourceId: '${widget.session.id}/${segment.id}',
                                sourceLabel:
                                    'Transcript · ${_timestamp(segment.startMs)}',
                                language: TargetLanguage.chineseCUV,
                              )
                            else
                              Text(
                                segment.text,
                                style: TextStyle(
                                  color: segment.isFinal
                                      ? colors.text
                                      : colors.muted,
                                  fontFamily: fontFamily,
                                  fontSize: fontSize,
                                  height: 1.9,
                                ),
                              ),
                            if (ref.watch(transcriptShowTranslationProvider))
                              _TranscriptEnglish(
                                segment: segment,
                                locale: widget.session.locale,
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
        if (widget.live && !_following)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SkinButton(
              style: SkinButtonStyle.tinted,
              onPressed: () {
                ref
                    .read(definitionPanelControllerProvider.notifier)
                    .closePanel();
                setState(() => _following = true);
                _followLatest();
              },
              icon: CupertinoIcons.arrow_down_to_line,
              child: Text(
                _finalCount > _countAtPause
                    ? 'Return to live · ${_finalCount - _countAtPause} new'
                    : 'Return to live',
              ),
            ),
          ),
      ],
    );
  }
}

class TranscriptHistoryScreen extends ConsumerWidget {
  const TranscriptHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(transcriptionProvider);
    final colors = AppColors.of(context);
    final sessions = state.sessions
        .where(
          (session) =>
              !state.status.isActive || session.id != state.session?.id,
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Saved transcripts')),
      body: RefreshIndicator(
        onRefresh: ref.read(transcriptionProvider.notifier).refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (state.error != null)
              _Notice(
                text: 'Unable to load saved transcripts.',
                icon: CupertinoIcons.info_circle,
                onRetry: () =>
                    ref.read(transcriptionProvider.notifier).refresh(),
              ),
            ...(sessions.isEmpty
                ? [
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Your transcripts will appear here after listening.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.muted),
                      ),
                    ),
                  ]
                : sessions
                      .map(
                        (session) => ListTile(
                          title: Text(session.title),
                          subtitle: Text(
                            '${_sessionDate(session.startedAt)} · '
                            '${session.segments.where((s) => s.isFinal).length} passages'
                            '${session.interrupted ? ' · interrupted' : ''}',
                          ),
                          trailing: const Icon(CupertinoIcons.chevron_right),
                          onTap: () =>
                              context.push('/listen/session/${session.id}'),
                        ),
                      )
                      .toList()),
          ],
        ),
      ),
    );
  }
}

class SavedTranscriptScreen extends ConsumerStatefulWidget {
  final String sessionId;
  const SavedTranscriptScreen({super.key, required this.sessionId});

  @override
  ConsumerState<SavedTranscriptScreen> createState() =>
      _SavedTranscriptScreenState();
}

class _SavedTranscriptScreenState extends ConsumerState<SavedTranscriptScreen> {
  late Future<TranscriptSession?> _session;

  @override
  void initState() {
    super.initState();
    _session = ref
        .read(transcriptionProvider.notifier)
        .readSession(widget.sessionId);
  }

  Future<void> _delete() async {
    final result = await GlassPresenter.showAlert(
      context,
      const GlassAlert(
        title: 'Delete transcript?',
        message: 'This saved transcript will be permanently removed.',
        actions: [
          GlassAction('cancel', 'Cancel', style: .cancel),
          GlassAction('delete', 'Delete', style: .destructive),
        ],
      ),
    );
    if (result is! GlassChosen || result.id != 'delete' || !mounted) return;
    try {
      await ref
          .read(transcriptionProvider.notifier)
          .deleteSession(widget.sessionId);
      if (mounted) context.pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to delete this transcript. Try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TranscriptSession?>(
    future: _session,
    builder: (context, snapshot) {
      final session = snapshot.data;
      return Scaffold(
        appBar: AppBar(
          title: Text(session?.title ?? 'Transcript'),
          actions: session == null
              ? null
              : [
                  IconButton(
                    tooltip: 'Transcript settings',
                    onPressed: () => showTranscriptSettingsSheet(
                      context,
                      locale: session.locale,
                    ),
                    icon: const Icon(CupertinoIcons.slider_horizontal_3),
                  ),
                  IconButton(
                    tooltip: 'Copy transcript',
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: session.plainText),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Transcript copied')),
                        );
                      }
                    },
                    icon: const Icon(CupertinoIcons.doc_on_doc),
                  ),
                  IconButton(
                    tooltip: 'Delete transcript',
                    onPressed: _delete,
                    icon: const Icon(CupertinoIcons.trash),
                  ),
                ],
        ),
        body: snapshot.connectionState != ConnectionState.done
            ? const Center(child: SkinSpinner())
            : session == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      snapshot.hasError
                          ? 'Unable to load this transcript.'
                          : 'Transcript not found.',
                    ),
                    if (snapshot.hasError)
                      SkinButton(
                        style: SkinButtonStyle.plain,
                        onPressed: () => setState(() {
                          _session = ref
                              .read(transcriptionProvider.notifier)
                              .readSession(widget.sessionId);
                        }),
                        child: const Text('Retry'),
                      ),
                  ],
                ),
              )
            : TranscriptView(session: session),
      );
    },
  );
}

class _Notice extends StatelessWidget {
  final String text;
  final IconData icon;
  final VoidCallback? onRetry;
  const _Notice({required this.text, required this.icon, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      width: double.infinity,
      color: colors.highlight,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: colors.text, fontSize: 13),
            ),
          ),
          if (onRetry != null)
            SkinButton(
              style: SkinButtonStyle.plain,
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}

String _timestamp(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

String _sessionDate(DateTime time) {
  final local = time.toLocal();
  return '${local.day}/${local.month}/${local.year} '
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}

class _TranscriptEnglish extends ConsumerWidget {
  final TranscriptSegment segment;
  final String locale;
  const _TranscriptEnglish({required this.segment, required this.locale});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final translation = ref.watch(
      transcriptTranslationProvider((
        text: segment.text,
        locale: locale,
        isFinal: segment.isFinal,
        revision: ref.watch(transcriptTranslationRevisionProvider),
      )),
    );
    final fontSize = ref.watch(transcriptEnglishFontSizeProvider);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: translation.when(
        data: (text) => Text(
          text,
          style: TextStyle(
            color: colors.muted,
            fontSize: fontSize,
            height: 1.5,
          ),
        ),
        loading: () => Text(
          'Translating…',
          style: TextStyle(color: colors.muted, fontSize: 12),
        ),
        error: (error, _) => Text(
          error is PlatformException
              ? error.message ?? 'Translation unavailable.'
              : 'Translation unavailable on this device.',
          style: TextStyle(color: colors.muted, fontSize: 12),
        ),
      ),
    );
  }
}
