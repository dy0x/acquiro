import 'dart:async';
import 'package:acquiro/data/preferences.dart';

import 'package:acquiro/services/native_form_sheet.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _sections = [
  NativeFormSection(
    header: 'Text',
    footer: 'Runs on your iPhone.',
    rows: [
      NativeFormStepper(
        id: 'size',
        title: 'Font size',
        symbol: 'textformat.size',
        value: 20,
        min: 14,
        max: 32,
        step: 2,
      ),
      NativeFormToggle(id: 'pinyin', title: 'Pinyin', value: true),
      NativeFormMenu(
        id: 'mode',
        title: 'Quality',
        subtitle: 'Fluent needs Apple Intelligence.',
        options: [
          NativeFormOption('fast', 'Fast'),
          NativeFormOption('fluent', 'Fluent'),
        ],
        selected: 'fast',
      ),
      NativeFormStatus(
        id: 'ready',
        title: 'Preparing…',
        busy: true,
        actionTitle: 'Retry',
      ),
    ],
  ),
];

void main() {
  test('sections and rows match the wire format the Swift sheet uses', () {
    expect(_sections.single.toMap(), {
      'header': 'Text',
      'footer': 'Runs on your iPhone.',
      'rows': [
        {
          'type': 'stepper',
          'id': 'size',
          'title': 'Font size',
          'symbol': 'textformat.size',
          'value': 20,
          'min': 14,
          'max': 32,
          'step': 2,
        },
        {'type': 'toggle', 'id': 'pinyin', 'title': 'Pinyin', 'value': true},
        {
          'type': 'menu',
          'id': 'mode',
          'title': 'Quality',
          'subtitle': 'Fluent needs Apple Intelligence.',
          'options': [
            {'id': 'fast', 'title': 'Fast'},
            {'id': 'fluent', 'title': 'Fluent'},
          ],
          'selected': 'fast',
        },
        {
          'type': 'status',
          'id': 'ready',
          'title': 'Preparing…',
          'busy': true,
          'error': false,
          'actionTitle': 'Retry',
        },
      ],
    });
    expect(const NativeFormSection(rows: []).toMap(), {'rows': <Object>[]});
    expect(const NativeFormStatus(id: 's', title: 'Ready').toMap(), {
      'type': 'status',
      'id': 's',
      'title': 'Ready',
      'busy': false,
      'error': false,
    });
  });

  test('events map to typed changes and actions', () {
    expect(
      NativeFormEvent.fromCall('changed', {'id': 'size', 'value': 22}),
      isA<NativeFormChanged>()
          .having((e) => e.id, 'id', 'size')
          .having((e) => e.value, 'value', 22),
    );
    expect(
      NativeFormEvent.fromCall('changed', {'id': 'pinyin', 'value': false}),
      isA<NativeFormChanged>().having((e) => e.value, 'value', false),
    );
    expect(
      NativeFormEvent.fromCall('changed', {'id': 'mode', 'value': 'fluent'}),
      isA<NativeFormChanged>().having((e) => e.value, 'value', 'fluent'),
    );
    expect(
      NativeFormEvent.fromCall('action', {'id': 'ready'}),
      isA<NativeFormAction>().having((e) => e.id, 'id', 'ready'),
    );
    expect(NativeFormEvent.fromCall('changed', {'id': 'x'}), isNull);
    expect(
      NativeFormEvent.fromCall('changed', {'id': 'x', 'value': 1.5}),
      isNull,
    );
    expect(NativeFormEvent.fromCall('other', {'id': 'x'}), isNull);
    expect(NativeFormEvent.fromCall('action', null), isNull);
  });

  test('results map to dismissed or a failure code', () {
    expect(
      NativeFormResult.fromMap({'action': 'dismissed'}),
      isA<NativeFormDismissed>(),
    );
    expect(
      NativeFormResult.fromMap({'error': 'busy'}),
      isA<NativeFormFailed>().having((r) => r.code, 'code', 'busy'),
    );
    expect(
      NativeFormResult.fromMap(null),
      isA<NativeFormFailed>().having((r) => r.code, 'code', 'malformed'),
    );
    expect(
      NativeFormResult.fromMap({'action': 'select'}),
      isA<NativeFormFailed>().having((r) => r.code, 'code', 'malformed'),
    );
  });

  testWidgets('show sends the theme, relays events, and stops updating once '
      'closed', (tester) async {
    const channel = MethodChannel('acquiro/native-form-sheet');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    final closed = Completer<Object?>();
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return call.method == 'show' ? closed.future : Future.value();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      MaterialApp(theme: buildTheme(AppThemeMode.dark), home: const SizedBox()),
    );
    final context = tester.element(find.byType(SizedBox));
    final events = <NativeFormEvent>[];
    final result = NativeFormSheet.show(
      context,
      title: 'Settings',
      sections: _sections,
      onEvent: events.add,
    );
    final args = calls.single.arguments as Map;
    expect(args['title'], 'Settings');
    expect(args['dark'], isTrue);
    expect(args['tint'], AppColors.of(context).accent.toARGB32());
    expect(args['background'], AppColors.dark.surface.toARGB32());
    expect(args['card'], AppColors.dark.divider.toARGB32());
    expect(args['text'], AppColors.dark.text.toARGB32());
    expect(args['muted'], AppColors.dark.muted.toARGB32());
    expect(args['large'], isTrue);
    expect((args['sections'] as List).single, _sections.single.toMap());

    expect(
      await NativeFormSheet.show(
        context,
        title: 'Again',
        sections: const [],
        onEvent: (_) {},
      ),
      isA<NativeFormFailed>().having((r) => r.code, 'code', 'busy'),
    );

    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('changed', {'id': 'size', 'value': 22}),
      ),
      (_) {},
    );
    expect(events.single, isA<NativeFormChanged>());

    await NativeFormSheet.update(const []);
    expect(calls.last.method, 'update');

    closed.complete({'action': 'dismissed'});
    expect(await result, isA<NativeFormDismissed>());
    final count = calls.length;
    await NativeFormSheet.update(const []);
    expect(calls.length, count);
  });

  testWidgets('a platform error becomes a failure result', (tester) async {
    const channel = MethodChannel('acquiro/native-form-sheet');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) => throw PlatformException(code: 'present-failed'),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppThemeMode.light),
        home: const SizedBox(),
      ),
    );
    expect(
      await NativeFormSheet.show(
        tester.element(find.byType(SizedBox)),
        title: 'Settings',
        sections: const [],
        onEvent: (_) {},
      ),
      isA<NativeFormFailed>().having((r) => r.code, 'code', 'present-failed'),
    );
  });
}
