import 'dart:async';

import 'package:acquiro/services/word_audio_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/widgets/word_audio_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  String? voice;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    voice = 'Mandarin test voice';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WordAudioService.channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'availability' => voice,
            'voices' =>
              voice == null
                  ? []
                  : [
                      {
                        'id': 'female',
                        'name': voice,
                        'language': 'zh-CN',
                        'gender': 'Female',
                      },
                      {
                        'id': 'male',
                        'name': 'Male voice',
                        'language': 'zh-TW',
                        'gender': 'Male',
                      },
                    ],
            'openSettings' => true,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WordAudioService.channel, null);
  });

  Future<void> showAudio(WidgetTester tester, {bool settings = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppThemeMode.light),
        home: Scaffold(body: WordAudioView(word: settings ? null : '你好')),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('new lookup reloads a voice selected elsewhere', (tester) async {
    await showAudio(tester);
    await WordAudioService().selectVoice('male');
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppThemeMode.light),
        home: const Scaffold(body: WordAudioView(word: '谢谢')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Play word'));
    await tester.pumpAndSettle();
    expect(calls.last.arguments['voiceId'], 'male');
  });

  testWidgets(
    'pending refresh blocks stale playback and selection resolves it',
    (tester) async {
      await showAudio(tester);
      final pending = Completer<Object?>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(WordAudioService.channel, (call) async {
            calls.add(call);
            if (call.method == 'voices') return pending.future;
            return null;
          });
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: const Scaffold(body: WordAudioView(word: '谢谢')),
        ),
      );
      await tester.tap(find.byTooltip('Play word'));
      expect(calls.where((call) => call.method == 'speak'), isEmpty);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: const Scaffold(body: WordAudioView()),
        ),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Male voice · zh-TW · Male').last);
      await tester.pumpAndSettle();
      expect(find.text('Checking Mandarin voices…'), findsNothing);
      pending.complete([]);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Preview voice'));
      await tester.pumpAndSettle();
      expect(calls.last.arguments['voiceId'], 'male');
    },
  );

  testWidgets('plays selected word with minimal controls', (tester) async {
    await showAudio(tester);
    await tester.tap(find.byTooltip('Play word'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'speak');
    expect(calls.last.arguments, {
      'text': '你好',
      'slow': false,
      'voiceId': 'female',
    });
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('Word audio'), findsNothing);
  });

  testWidgets(
    'missing voice disables playback and provides download guidance',
    (tester) async {
      voice = null;
      await showAudio(tester);
      expect(
        find.text('Set up a Mandarin voice in AI settings.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Play word'));
      expect(calls.where((call) => call.method == 'speak'), isEmpty);
      expect(find.text('Open Settings'), findsNothing);
      expect(find.text('Check again'), findsNothing);
    },
  );
  testWidgets('selects installed voice, saves it and previews a sentence', (
    tester,
  ) async {
    await showAudio(tester, settings: true);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Male voice · zh-TW · Male').last);
    await tester.pumpAndSettle();
    expect(await WordAudioService().selectedVoiceId(), 'male');
    await tester.tap(find.byTooltip('Preview voice'));
    await tester.pumpAndSettle();
    expect(calls.last.arguments, {
      'text': '你好，很高兴认识你。',
      'slow': false,
      'voiceId': 'male',
    });
    await showAudio(tester);
    await tester.tap(find.byTooltip('Play word'));
    await tester.pumpAndSettle();
    expect(calls.last.arguments['voiceId'], 'male');
  });
}
