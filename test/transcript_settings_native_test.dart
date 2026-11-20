import 'dart:async';

import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/data/transcript_translation_provider.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/popup_route_observer.dart';
import 'package:acquiro/widgets/transcript_settings_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _form = MethodChannel('acquiro/native-form-sheet');
const _translation = MethodChannel('acquiro/translation');

void main() {
  late List<MethodCall> calls;
  late ProviderContainer container;

  Map<String, Map> rows() => {
    for (final section in (calls.last.arguments as Map)['sections'] as List)
      for (final row in (section as Map)['rows'] as List)
        (row as Map)['id'] as String: row,
  };

  Future<void> send(WidgetTester tester, String method, Map args) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        _form.name,
        _form.codec.encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  Future<void> open(
    WidgetTester tester, {
    required Future<Object?> Function() show,
    required Future<Object?> Function(MethodCall) translation,
    TargetPlatform platform = TargetPlatform.iOS,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    calls = [];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_form, (call) {
      calls.add(call);
      return call.method == 'show' ? show() : Future.value();
    });
    messenger.setMockMethodCallHandler(_translation, translation);
    addTearDown(() {
      messenger.setMockMethodCallHandler(_form, null);
      messenger.setMockMethodCallHandler(_translation, null);
    });
    container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.dark),
          navigatorObservers: [PopupRouteObserver()],
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showTranscriptSettingsSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
  }

  testWidgets('on iOS, transcript settings open as a native form that edits '
      'the transcript preferences', (tester) async {
    final closed = Completer<Object?>();
    await open(
      tester,
      show: () => closed.future,
      translation: (_) async => 'ready',
    );
    expect(find.byType(BottomSheet), findsNothing);
    final show = calls.first;
    expect(show.method, 'show');
    expect((show.arguments as Map)['title'], 'Transcript settings');
    expect((show.arguments as Map)['dark'], isTrue);
    expect(rows()['zhSize'], containsPair('value', 20));
    expect(rows()['zhSize'], containsPair('min', 14));
    expect(rows()['zhSize'], containsPair('max', 32));
    expect(rows()['enSize'], containsPair('value', 16));
    expect(rows()['mode'], containsPair('selected', 'fast'));
    expect(rows().keys, containsAll(['tone', 'pinyin', 'translation']));
    expect(
      rows()['status'],
      containsPair('title', 'Chinese–English ready offline.'),
    );
    expect(rows()['status'], isNot(contains('actionTitle')));

    await send(tester, 'changed', {'id': 'zhSize', 'value': 22});
    expect(container.read(transcriptFontSizeProvider), 22);
    expect(calls.last.method, 'update');
    expect(rows()['zhSize'], containsPair('value', 22));

    await send(tester, 'changed', {'id': 'enSize', 'value': 40});
    expect(container.read(transcriptEnglishFontSizeProvider), 32);

    await send(tester, 'changed', {'id': 'pinyin', 'value': true});
    expect(container.read(transcriptShowPinyinProvider), isTrue);
    expect(rows()['pinyin'], containsPair('value', true));

    await send(tester, 'changed', {'id': 'mode', 'value': 'fluent'});
    expect(
      container.read(transcriptTranslationModeProvider),
      TranscriptTranslationMode.fluent,
    );

    container.read(transcriptToneColoringProvider.notifier).state = true;
    expect(rows()['tone'], containsPair('value', true));

    closed.complete({'action': 'dismissed'});
    await tester.pump();
    final count = calls.length;
    container.read(transcriptFontSizeProvider.notifier).state = 30;
    expect(calls.length, count, reason: 'no updates after the sheet closes');
  });

  testWidgets('the native status row shows checking, failure, preparing and '
      'ready', (tester) async {
    final closed = Completer<Object?>();
    final status = Completer<String>();
    final download = Completer<void>();
    var prepares = 0;
    await open(
      tester,
      show: () => closed.future,
      translation: (call) async {
        if (call.method == 'resourceStatus') return status.future;
        prepares++;
        if (prepares == 1) throw PlatformException(code: 'translation_failed');
        await download.future;
        return null;
      },
    );
    expect(rows()['status'], containsPair('busy', true));
    expect(
      rows()['status'],
      containsPair('title', 'Checking language resources…'),
    );

    await send(tester, 'action', {'id': 'status'});
    expect(prepares, 0, reason: 'setup waits for the check');

    status.complete('downloadRequired');
    await tester.pump();
    expect(rows()['status'], containsPair('busy', false));
    expect(
      rows()['status'],
      containsPair('actionTitle', 'Download Chinese–English'),
    );

    await send(tester, 'action', {'id': 'status'});
    await tester.pump();
    expect(rows()['status'], containsPair('error', true));
    expect(
      rows()['status'],
      containsPair(
        'title',
        'Language setup failed. Check your connection and retry.',
      ),
    );
    expect(rows()['status'], containsPair('actionTitle', 'Retry setup'));

    await send(tester, 'action', {'id': 'status'});
    expect(rows()['status'], containsPair('busy', true));
    expect(
      rows()['status'],
      containsPair('actionTitle', 'Preparing / downloading…'),
    );
    await send(tester, 'action', {'id': 'status'});
    expect(prepares, 2, reason: 'no second setup while one is running');

    download.complete();
    await tester.pump();
    expect(
      rows()['status'],
      containsPair('title', 'Chinese–English ready offline.'),
    );
    expect(rows()['status'], isNot(contains('actionTitle')));
    expect(container.read(transcriptShowTranslationProvider), isTrue);
    expect(container.read(transcriptTranslationRevisionProvider), 1);
    closed.complete({'action': 'dismissed'});
    await tester.pump();
  });

  testWidgets('if iOS cannot present the form, the Flutter sheet opens', (
    tester,
  ) async {
    await open(
      tester,
      show: () async => {'error': 'present-failed'},
      translation: (_) async => 'ready',
    );
    await tester.pumpAndSettle();
    expect(find.byType(TranscriptSettingsSheet), findsOneWidget);
  });

  testWidgets('a busy form does not open a second sheet', (tester) async {
    await open(
      tester,
      show: () async => {'error': 'busy'},
      translation: (_) async => 'ready',
    );
    await tester.pumpAndSettle();
    expect(find.byType(TranscriptSettingsSheet), findsNothing);
  });

  testWidgets('off iOS, the Flutter sheet opens and counts as a popup', (
    tester,
  ) async {
    final depth = popupRouteDepth.value;
    await open(
      tester,
      show: () async => throw StateError('unused'),
      translation: (_) async => 'ready',
      platform: TargetPlatform.android,
    );
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(find.byType(TranscriptSettingsSheet), findsOneWidget);
    expect(popupRouteDepth.value, depth + 1);
    Navigator.of(tester.element(find.byType(TranscriptSettingsSheet))).pop();
    await tester.pumpAndSettle();
    expect(popupRouteDepth.value, depth);
  });
}
