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
    required NativeLanguage nativeLanguage,
  }) {
    return _runTask(
      apiKey: apiKey,
      selection: selection,
      nativeLanguage: nativeLanguage,
      task: AiTask.explain,
    );
  }

  static Future<String> breakDownSentence({
    required String apiKey,
    required ReaderSelection selection,
    required NativeLanguage nativeLanguage,
  }) {
    return _runTask(
      apiKey: apiKey,
      selection: selection,
      nativeLanguage: nativeLanguage,
      task: AiTask.breakdown,
    );
  }

  static Future<String> translateSelection({
    required String apiKey,
    required ReaderSelection selection,
    required NativeLanguage nativeLanguage,
  }) {
    return _runTask(
      apiKey: apiKey,
      selection: selection,
      nativeLanguage: nativeLanguage,
      task: AiTask.translate,
    );
  }

  static Future<String> _runTask({
    required String apiKey,
    required ReaderSelection selection,
    required NativeLanguage nativeLanguage,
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
        'input': _buildPrompt(selection, nativeLanguage, task),
        'max_output_tokens': 500,
      }),
    );

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      final error = body['error'];
      final message = error is Map<String, dynamic>
          ? error['message'] as String? ??
                'Request failed (${response.statusCode})'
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

  static String _buildPrompt(
    ReaderSelection selection,
    NativeLanguage nativeLanguage,
    AiTask task,
  ) {
    final language = selection.language == TargetLanguage.chineseCUV
        ? (selection.isTranscript
              ? 'Modern spoken Mandarin Chinese (lecture or conversation transcript)'
              : 'Chinese (Biblical/Classical register)')
        : 'Latin (Vulgate)';
    final passage = selection.isTranscript ? 'transcript passage' : 'verse';
    final passageLabel = selection.isTranscript ? 'Passage' : 'Verse';
    final responseLanguage = nativeLanguage.displayName;
    final glossLine = selection.glosses.take(3).join('; ');
    final verseContext = selection.verseContext?.trim();
    final contextLine = verseContext == null || verseContext.isEmpty
        ? ''
        : '\n$passageLabel context: "$verseContext"';

    return switch (task) {
      AiTask.explain =>
        '''
You are a careful language tutor for $language.

Respond in $responseLanguage only. Do not explain in the source language unless quoting the selected word.

Explain what the word "${selection.selectedText}"${selection.reading.isNotEmpty ? ' (${selection.reading})' : ''} means in this $passage context. Dictionary glosses: $glossLine.$contextLine

Be concise and practical. Cover:
- likely meaning in context
- grammar or morphology
- why that sense fits this $passage

Return 3 short paragraphs with these exact labels, but write the content in $responseLanguage:
Meaning:
Grammar:
Context:
''',
      AiTask.breakdown =>
        '''
You are a careful language tutor for $language.

Respond in $responseLanguage only, except for source-language segment headings copied from the $passage.

Break down the $passage context into meaningful phrases for a learner. Focus especially on the selected word "${selection.selectedText}"${selection.reading.isNotEmpty ? ' (${selection.reading})' : ''}.
$contextLine

Dictionary glosses for the selected word: $glossLine.

Rules:
- Use the actual $passage context if present; do not invent a different sentence.
- Split into 2-6 short source-language segments in passage order.
- For each segment, give a natural meaning in $responseLanguage.
- Explain grammar only when useful, especially for the selected word.
- Keep it compact and learner-friendly.

Return this exact structure:
Sentence breakdown:

[source-language segment]
Meaning:
[meaning in $responseLanguage]
Explanation:
[short explanation in $responseLanguage]

[source-language segment]
Meaning:
[meaning in $responseLanguage]
Explanation:
[short explanation in $responseLanguage]
''',
      AiTask.translate =>
        '''
You are a careful translator for $language.

Respond in $responseLanguage only. Translate the selected word "${selection.selectedText}"${selection.reading.isNotEmpty ? ' (${selection.reading})' : ''} and its $passage context into natural $responseLanguage.
Dictionary glosses: $glossLine.$contextLine

Return these exact labels, but write the content in $responseLanguage:
Word:
[short word translation]

$passageLabel:
[natural translation of the relevant sentence or $passage]

Note:
[one short note about nuance or ambiguity]
''',
    };
  }
}
