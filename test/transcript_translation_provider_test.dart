import 'package:acquiro/data/transcript_translation_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Translator extends TranscriptTranslationService {
  final requests = <String>[];

  @override
  Future<String> translate(String text, String locale) async {
    requests.add(text);
    return 'English: $text';
  }
}

void main() {
  testWidgets('superseded partial text is not sent for translation', (
    tester,
  ) async {
    final service = _Translator();
    final container = ProviderContainer(
      overrides: [
        transcriptTranslationServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    final first = container.listen(
      transcriptTranslationProvider((
        text: '神',
        locale: 'zh-TW',
        isFinal: false,
        revision: 0,
      )),
      (_, _) {},
    );
    await tester.pump(const Duration(milliseconds: 400));
    first.close();
    container.listen(
      transcriptTranslationProvider((
        text: '神爱',
        locale: 'zh-TW',
        isFinal: false,
        revision: 0,
      )),
      (_, _) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(service.requests, ['神爱']);
  });

  test('final text translates immediately', () async {
    final service = _Translator();
    final container = ProviderContainer(
      overrides: [
        transcriptTranslationServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    final result = await container.read(
      transcriptTranslationProvider((
        text: '神',
        locale: 'zh-CN',
        isFinal: true,
        revision: 0,
      )).future,
    );
    expect(result, 'English: 神');
    expect(service.requests, ['神']);
  });
}
