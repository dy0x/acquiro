import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/language.dart';

class GrammarService {
  static const _endpoint = 'https://api.anthropic.com/v1/messages';
  static const _model = 'claude-sonnet-4-6';

  static Future<String> explain({
    required String apiKey,
    required String word,
    required String reading,
    required List<String> glosses,
    required TargetLanguage language,
    String? verseContext,
  }) async {
    final langLabel = language == TargetLanguage.chineseCUV
        ? 'Chinese (Classical/Biblical)'
        : 'Latin (Vulgate)';
    final glossLine = glosses.take(3).join('; ');
    final contextLine = verseContext != null
        ? '\n\nVerse context: "$verseContext"'
        : '';

    final prompt =
        '''You are a grammar tutor for $langLabel.
Explain the grammar of the word "$word"${reading.isNotEmpty ? ' ($reading)' : ''}, which means "$glossLine".$contextLine

Be concise. Cover: word class, morphological form (case/number/gender for Latin nouns/adjectives; tense/mood/voice/person/number for verbs; tone/character breakdown for Chinese), and a brief note on how it functions in context if a verse was provided. 3-5 sentences max.''';

    final response = await http.post(
      Uri.parse(_endpoint),
      headers: {
        'x-api-key': apiKey,
        'anthropic-version': '2023-06-01',
        'content-type': 'application/json',
      },
      body: jsonEncode({
        'model': _model,
        'max_tokens': 300,
        'messages': [
          {'role': 'user', 'content': prompt},
        ],
      }),
    );

    if (response.statusCode != 200) {
      final body = jsonDecode(response.body);
      final msg =
          body['error']?['message'] ??
          'Request failed (${response.statusCode})';
      throw Exception(msg);
    }

    final body = jsonDecode(response.body);
    return (body['content'] as List).first['text'] as String;
  }
}
