import 'package:acquiro/services/word_audio_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/widgets/word_audio_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  String? voice;

  setUp(() {
    calls.clear();
    voice = 'Mandarin test voice';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WordAudioService.channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'availability' => voice,
            'openSettings' => true,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WordAudioService.channel, null);
  });

  Future<void> showAudio(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppThemeMode.light),
        home: const Scaffold(body: WordAudioView(word: '你好')),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('plays selected word and slow audio through Apple channel', (
    tester,
  ) async {
    await showAudio(tester);
    await tester.tap(find.text('Play word'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'speak');
    expect(calls.last.arguments, {'text': '你好', 'slow': false});
    await tester.tap(find.text('Play slowly'));
    await tester.pumpAndSettle();
    expect(calls.last.arguments, {'text': '你好', 'slow': true});
  });

  testWidgets('missing voice disables playback and provides Settings', (
    tester,
  ) async {
    voice = null;
    await showAudio(tester);
    expect(find.text('No Mandarin voice available.'), findsOneWidget);
    await tester.tap(find.text('Play word'));
    expect(calls.where((call) => call.method == 'speak'), isEmpty);
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'openSettings');
  });
}
