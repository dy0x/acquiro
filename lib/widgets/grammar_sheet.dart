import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../models/dictionary_entry.dart';
import '../models/language.dart';
import '../models/ai_configuration.dart';
import '../models/reader_selection.dart';
import '../services/ai_service.dart';
import '../theme/app_theme.dart';

Future<void> showGrammarSheet({
  required BuildContext context,
  required DictionaryEntry entry,
  required AppColors colors,
  String? verseContext,
}) {
  final container = ProviderScope.containerOf(context);
  final configuration = container.read(aiConfigurationProvider);
  final service = container.read(aiServiceProvider);
  final language = container.read(targetLanguageProvider);
  final nativeLanguage = container.read(nativeLanguageProvider);

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _GrammarSheet(
      entry: entry,
      colors: colors,
      language: language,
      nativeLanguage: nativeLanguage,
      verseContext: verseContext,
      configuration: configuration,
      service: service,
    ),
  );
}

class _GrammarSheet extends StatefulWidget {
  final DictionaryEntry entry;
  final AppColors colors;
  final TargetLanguage language;
  final NativeLanguage nativeLanguage;
  final String? verseContext;
  final AiConfiguration configuration;
  final AiService service;

  const _GrammarSheet({
    required this.entry,
    required this.colors,
    required this.language,
    required this.nativeLanguage,
    required this.verseContext,
    required this.configuration,
    required this.service,
  });

  @override
  State<_GrammarSheet> createState() => _GrammarSheetState();
}

class _GrammarSheetState extends State<_GrammarSheet> {
  String? _result;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final text = await widget.service.run(
        task: AiTask.explain,
        configuration: widget.configuration,
        selection: ReaderSelection(
          entry: widget.entry,
          selectedText: widget.entry.term,
          tokenIndex: 0,
          verseContext: widget.verseContext,
          bookAbbr: '',
          chapter: 0,
          verse: 0,
          language: widget.language,
          anchorPosition: Offset.zero,
        ),
        nativeLanguage: widget.nativeLanguage,
      );
      if (mounted) {
        setState(() {
          _result = text;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          12,
          24,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              widget.entry.term,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
            if (widget.entry.reading.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                widget.entry.reading,
                style: TextStyle(
                  fontSize: 15,
                  fontStyle: FontStyle.italic,
                  color: colors.muted,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Grammar explanation',
              style: TextStyle(
                fontSize: 13,
                color: colors.muted,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: colors.divider),
            const SizedBox(height: 16),
            if (_loading)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.muted,
                  ),
                ),
              )
            else if (_error != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _error!,
                    style: TextStyle(
                      fontSize: 15,
                      color: colors.text,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _error = null;
                        _loading = true;
                      });
                      _fetch();
                    },
                    child: Text('Retry', style: TextStyle(color: colors.muted)),
                  ),
                ],
              )
            else
              Text(
                _result!,
                style: TextStyle(fontSize: 16, color: colors.text, height: 1.6),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
