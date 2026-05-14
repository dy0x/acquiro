import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/language.dart';
import '../models/reader_selection.dart';

enum AiTask { explain, breakdown, translate }

class AiService {
  AiService._();

  static const _endpoint = 'https://api.openai.com/v1/responses';
  static const _model = 'gpt-5.4-mini';

  static Future<String> explainWordInContext({
    required String apiKey,
    required ReaderSelection selection,
  }) {
    return _runTask(
      apiKey: apiKey,
      selection: selection,
      task: AiTask.explain,
    );
  }

  static Future<String> breakDownSentence({
    required String apiKey,
    required ReaderSelection selection,
  }) {
    return _runTask(
      apiKey: apiKey,
      selection: selection,
      task: AiTask.breakdown,
    );
  }

  static Future<String> translateSelection({
    required String apiKey,
    required ReaderSelection selection,
  }) {
    return _runTask(
      apiKey: apiKey,
      selection: selection,
      task: AiTask.translate,
    );
  }

  static Future<String> _runTask({
    required String apiKey,
    required ReaderSelection selection,
    required AiTask task,
  }) async {
    if (apiKey.isEmpty) {
      throw Exception('No OpenAI API key set. Add it in More -> Settings.');
    }

    final response = await http.post(
      Uri.parse(_endpoint),
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': _model,
        'input': _buildPrompt(selection, task),
        'max_output_tokens': 500,
      }),
    );

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      final error = body['error'];
      final message = error is Map<String, dynamic>
          ? error['message'] as String? ?? 'Request failed (${response.statusCode})'
          : 'Request failed (${response.statusCode})';
      throw Exception(message);
    }

    final outputText = body['output_text'];
    if (outputText is String && outputText.trim().isNotEmpty) {
      return outputText.trim();
    }

    final output = body['output'];
    if (output is List) {
      final buffer = StringBuffer();
      for (final item in output) {
        if (item is! Map<String, dynamic>) continue;
        final content = item['content'];
        if (content is! List) continue;
        for (final part in content) {
          if (part is! Map<String, dynamic>) continue;
          final text = part['text'];
          if (text is String && text.trim().isNotEmpty) {
            if (buffer.isNotEmpty) buffer.writeln();
            buffer.write(text.trim());
          }
        }
      }
      if (buffer.isNotEmpty) return buffer.toString();
    }

    throw Exception('OpenAI returned an empty response.');
  }

  static String _buildPrompt(ReaderSelection selection, AiTask task) {
    final language = selection.language == TargetLanguage.chineseCUV
        ? 'Chinese (Biblical/Classical register)'
        : 'Latin (Vulgate)';
    final glossLine = selection.glosses.take(3).join('; ');
    final verseContext = selection.verseContext?.trim();
    final contextLine = verseContext == null || verseContext.isEmpty
        ? ''
        : '\nVerse context: "$verseContext"';

    return switch (task) {
      AiTask.explain => '''
You are a careful language tutor for $language.

Explain what the word "${selection.selectedText}"${selection.reading.isNotEmpty ? ' (${selection.reading})' : ''} means in this verse context. Dictionary glosses: $glossLine.$contextLine

Be concise and practical. Cover:
- likely meaning in context
- grammar or morphology
- why that sense fits this verse

Return 3 short paragraphs with labels:
Meaning:
Grammar:
Context:
''',
      AiTask.breakdown => '''
You are a careful language tutor for $language.

Break down this sentence for a learner, focusing especially on the selected word "${selection.selectedText}"${selection.reading.isNotEmpty ? ' (${selection.reading})' : ''}.
$contextLine

If the verse context is missing, use the selected word and glosses: $glossLine.

Return compact learner-friendly output in this exact structure:
Sentence breakdown:

[segment]

Meaning:
[plain English]
Explanation:
[short explanation]

Use 2-6 segments depending on the sentence length.
''',
      AiTask.translate => '''
You are a careful translator for $language.

Translate the selected word "${selection.selectedText}"${selection.reading.isNotEmpty ? ' (${selection.reading})' : ''} and its verse context into natural English.
Dictionary glosses: $glossLine.$contextLine

Return:
Word:
[short word translation]

Verse:
[natural English translation of the relevant sentence or verse]

Note:
[one short note about nuance or ambiguity]
''',
    };
  }
}
