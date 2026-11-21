import 'dart:async';

import 'package:acquiro/services/word_audio_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/widgets/native_menu_button.dart';
import 'package:acquiro/widgets/word_audio_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';

void main() {
  test('voice labels remove only repeated quality', () {
    expect(
      audioVoiceLabel('Han (Premium) · zh-CN · Male · Premium'),
      'Han (Premium) · zh-CN · Male',
    );
    expect(
      audioVoiceLabel('Ting (Enhanced) · zh-CN · Enhanced'),
      'Ting (Enhanced) · zh-CN',
    );
    expect(audioVoiceLabel('Han · zh-CN · Premium'), 'Han · zh-CN · Premium');
    expect(
      audioVoiceLabel('Han (Premium) · zh-CN · Enhanced'),
      'Han (Premium) · zh-CN · Enhanced',
    );
  });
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
      _AudioTestApp(
        home: Scaffold(body: WordAudioView(word: settings ? null : '你好')),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('new lookup reloads a voice selected elsewhere', (tester) async {
    await showAudio(tester);
    await WordAudioService().selectVoice('male');
    await tester.pumpWidget(
      _AudioTestApp(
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
        _AudioTestApp(
          home: const Scaffold(body: WordAudioView(word: '谢谢')),
        ),
      );
      await tester.tap(find.byTooltip('Play word'));
      expect(calls.where((call) => call.method == 'speak'), isEmpty);
      await tester.pumpWidget(
        _AudioTestApp(home: const Scaffold(body: WordAudioView())),
      );
      expect(find.text('Checking voices…'), findsOneWidget);
      pending.complete([
        {
          'id': 'male',
          'name': 'Male voice',
          'language': 'zh-TW',
          'gender': 'Male',
        },
      ]);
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
    expect(find.byType(NativeMenuButton<String?>), findsNothing);
    expect(find.byTooltip('Preview voice'), findsNothing);
    await tester.tap(find.text('Voice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Male voice · zh-TW · Male'));
    await tester.pumpAndSettle();
    expect(await WordAudioService().selectedVoiceId(), 'male');
    expect(find.text('Mandarin voice'), findsNothing);
    expect(find.byType(WordAudioView), findsOneWidget);
    expect(
      GoRouter.of(tester.element(find.byType(WordAudioView))).state.uri.path,
      '/audio',
    );
    await tester.tap(find.text('Voice'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Mandarin voice'), findsNothing);
    expect(find.byType(WordAudioView), findsOneWidget);
    expect(
      GoRouter.of(tester.element(find.byType(WordAudioView))).state.uri.path,
      '/audio',
    );
    expect(await WordAudioService().selectedVoiceId(), 'male');
  });

  testWidgets('missing voice disables playback and provides download guidance', (
    tester,
  ) async {
    voice = null;
    await showAudio(tester);
    expect(find.text('No Mandarin voice installed'), findsOneWidget);
    await tester.tap(find.byTooltip('Play word'));
    expect(calls.where((call) => call.method == 'speak'), isEmpty);
    expect(find.text('Add more voices'), findsOneWidget);
    expect(find.byTooltip('Preview voice'), findsNothing);
    await tester.tap(find.text('Add more voices'));
    await tester.pumpAndSettle();
    expect(find.text('Add a Mandarin voice'), findsOneWidget);
    expect(
      find.text(
        'Open Settings › Accessibility › Read & Speak › Voices › Chinese, then download a Mandarin voice. Come back here and reopen this screen.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Open Settings'), findsNothing);
    expect(find.text('Check again'), findsNothing);
  });
  testWidgets('selects installed voice, saves it and previews a sentence', (
    tester,
  ) async {
    await showAudio(tester, settings: true);
    await tester.tap(find.byType(NativeMenuButton<String?>));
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

class _AudioTestApp extends StatefulWidget {
  const _AudioTestApp({required this.home});

  final Widget home;

  @override
  State<_AudioTestApp> createState() => _AudioTestAppState();
}

class _AudioTestAppState extends State<_AudioTestApp> {
  late final home = ValueNotifier<Widget>(widget.home);

  late final GoRouter router = GoRouter(
    initialLocation: '/audio',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(body: Text('Home')),
        routes: [
          GoRoute(
            path: 'audio',
            builder: (context, state) => ValueListenableBuilder<Widget>(
              valueListenable: home,
              builder: (context, child, _) => child,
            ),
          ),
        ],
      ),
    ],
  );

  @override
  void didUpdateWidget(covariant _AudioTestApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    home.value = widget.home;
  }

  @override
  void dispose() {
    router.dispose();
    home.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    theme: buildTheme(AppThemeMode.light),
    routerConfig: router,
  );
}
