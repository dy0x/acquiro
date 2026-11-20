import 'dart:async';

import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/screens/more_screen.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the debug Bridge proof in More round-trips edits', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('acquiro/native-form-sheet');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    final closed = Completer<Object?>();
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return call.method == 'show' ? closed.future : Future.value();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    List<Map> rows() => [
      for (final section in (calls.last.arguments as Map)['sections'] as List)
        for (final row in (section as Map)['rows'] as List) row as Map,
    ];

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: const MoreScreen(),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Bridge proof'), 200);
    await tester.tap(find.text('Bridge proof'));
    await tester.pump();
    expect(calls.single.method, 'show');
    expect(rows().first, containsPair('value', 20));

    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('changed', {'id': 'size', 'value': 22}),
      ),
      (_) {},
    );
    expect(calls.last.method, 'update');
    expect(rows().first, containsPair('value', 22));

    closed.complete({'action': 'dismissed'});
    await tester.pump();
  });
}
