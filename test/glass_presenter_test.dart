import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/services/glass_presenter.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/native_menu_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _clear = GlassAlert(
  title: 'Clear all recent searches?',
  actions: [
    GlassAction('cancel', 'Cancel', style: .cancel),
    GlassAction('clear', 'Clear', style: .destructive),
  ],
);

Future<BuildContext> _pumpHost(WidgetTester tester, [Widget? child]) async {
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(AppThemeMode.sepia, AppAccent.teal),
      home: Scaffold(
        body: Builder(
          builder: (c) {
            context = c;
            return child ?? const SizedBox();
          },
        ),
      ),
    ),
  );
  return context;
}

void main() {
  test('requests match the wire format the Swift presenter reads', () {
    expect(_clear.toMap(), {
      'title': 'Clear all recent searches?',
      'actions': [
        {'id': 'cancel', 'title': 'Cancel', 'style': 'cancel'},
        {'id': 'clear', 'title': 'Clear', 'style': 'destructive'},
      ],
    });
    expect(const GlassAction('copy', 'Copy verse').toMap()['style'], 'normal');
    expect(
      const NativeMenuItem(
        3,
        'Mei',
        symbol: 'person',
      ).toMap(id: '0', selected: true),
      {'id': '0', 'title': 'Mei', 'symbol': 'person', 'selected': true},
    );
  });

  test('results parse a choice, a cancel and anything else', () {
    expect(
      GlassResult.fromMap({'id': 'clear'}),
      isA<GlassChosen>().having((r) => r.id, 'id', 'clear'),
    );
    expect(GlassResult.fromMap({'cancelled': true}), isA<GlassCancelled>());
    expect(
      GlassResult.fromMap(null),
      isA<GlassFailed>().having((r) => r.code, 'code', 'malformed'),
    );
  });

  testWidgets('on iOS the theme goes to UIKit and errors come back typed', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('acquiro/presenter'),
      (call) async {
        calls.add(call);
        throw PlatformException(code: 'busy', message: 'still open');
      },
    );
    final context = await _pumpHost(tester);

    final result = await GlassPresenter.showAlert(context, _clear);

    expect(result, isA<GlassFailed>().having((r) => r.code, 'code', 'busy'));
    final args = calls.single.arguments as Map;
    expect(calls.single.method, 'showAlert');
    expect(args['dark'], isFalse, reason: 'sepia is a light theme');
    expect(args['tint'], AppColors.of(context).accent.toARGB32());
  });

  testWidgets('the Flutter alert returns the chosen action', (tester) async {
    final context = await _pumpHost(tester);
    final result = GlassPresenter.showAlert(context, _clear);
    await tester.pumpAndSettle();

    expect(
      await GlassPresenter.showAlert(context, _clear),
      isA<GlassFailed>().having((r) => r.code, 'code', 'busy'),
    );
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(await result, isA<GlassChosen>().having((r) => r.id, 'id', 'clear'));
    expect(find.text('Clear all recent searches?'), findsNothing);
  });

  testWidgets('dismissCurrent cancels the Flutter action sheet', (
    tester,
  ) async {
    final context = await _pumpHost(tester);
    final result = GlassPresenter.showActionSheet(
      context,
      const GlassAlert(
        actions: [GlassAction('remove', 'Remove "light"', style: .destructive)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Remove "light"'), findsOneWidget);

    await GlassPresenter.dismissCurrent();
    await tester.pumpAndSettle();

    expect(await result, isA<GlassCancelled>());
    expect(find.text('Remove "light"'), findsNothing);
  });

  testWidgets('the Flutter menu button reports the chosen value', (
    tester,
  ) async {
    int? chosen;
    await _pumpHost(
      tester,
      NativeMenuButton<int>(
        label: 'Voice',
        selected: 1,
        items: const [NativeMenuItem(1, 'Mei'), NativeMenuItem(2, 'Tian')],
        onSelected: (value) => chosen = value,
      ),
    );

    await tester.tap(find.text('Mei'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tian').last);
    await tester.pumpAndSettle();

    expect(chosen, 2);
  });
}
