import 'dart:async';

import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/data/saved_verses_provider.dart';
import 'package:acquiro/models/saved_verse.dart';
import 'package:acquiro/screens/more_screen.dart';
import 'package:acquiro/services/native_list_sheet.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _first = SavedVerse(bookAbbr: 'GEN', chapter: 1, verse: 1, text: '起初');
const _second = SavedVerse(bookAbbr: 'GEN', chapter: 1, verse: 2, text: '地');

void main() {
  test('rows and results match the wire format the Swift sheet uses', () {
    expect(const NativeListRow(id: 'a', title: 'Mei').toMap(), {
      'id': 'a',
      'title': 'Mei',
      'checked': false,
      'deletable': false,
      'tappable': false,
    });
    expect(
      const NativeListRow(
        id: 'b',
        title: 'Gen 1:1',
        subtitle: '起初',
        checked: true,
        deletable: true,
        tappable: true,
      ).toMap(),
      containsPair('subtitle', '起初'),
    );
    expect(
      NativeListResult.fromMap({'action': 'select', 'id': 'b'}),
      isA<NativeListSelected>().having((r) => r.id, 'id', 'b'),
    );
    expect(
      NativeListResult.fromMap({'action': 'dismissed'}),
      isA<NativeListDismissed>(),
    );
    expect(
      NativeListResult.fromMap({'error': 'busy'}),
      isA<NativeListFailed>().having((r) => r.code, 'code', 'busy'),
    );
    expect(
      NativeListResult.fromMap(null),
      isA<NativeListFailed>().having((r) => r.code, 'code', 'malformed'),
    );
  });

  testWidgets('on iOS, Saved verses opens the native sheet and keeps it in '
      'sync through delete, Undo and saves elsewhere', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('acquiro/native-sheet');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    final closed = Completer<Object?>();
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return call.method == 'show' ? closed.future : Future.value();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<void> event(String method, String id) =>
        messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall(method, {'id': id})),
          (_) {},
        );
    List<Object?> rowIds() => [
      for (final row in (calls.last.arguments as Map)['rows'] as List)
        (row as Map)['id'],
    ];

    final container = ProviderContainer(
      overrides: [
        savedVersesProvider.overrideWith(() => SavedVersesNotifier([_first])),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: const MoreScreen(),
        ),
      ),
    );
    await tester.tap(find.text('Saved Verses'));
    await tester.pump();
    expect(calls.single.method, 'show');
    expect(rowIds(), ['GEN 1:1']);
    final args = calls.single.arguments as Map;
    expect(args['background'], AppColors.light.surface.toARGB32());
    expect(args['card'], AppColors.light.divider.toARGB32());
    expect(args['text'], AppColors.light.text.toARGB32());
    expect(args['muted'], AppColors.light.muted.toARGB32());
    expect(find.byType(BottomSheet), findsNothing);

    await event('delete', 'GEN 1:1');
    expect(container.read(savedVersesProvider), isEmpty);
    expect(calls.last.method, 'update');
    expect(rowIds(), isEmpty);

    await event('undo', 'GEN 1:1');
    expect(container.read(savedVersesProvider), [_first]);
    expect(rowIds(), ['GEN 1:1']);

    container.read(savedVersesProvider.notifier).toggle(_second);
    expect(rowIds(), ['GEN 1:1', 'GEN 1:2']);

    closed.complete({'action': 'dismissed'});
    await tester.pump();
    final count = calls.length;
    container.read(savedVersesProvider.notifier).toggle(_second);
    expect(calls.length, count, reason: 'no updates after the sheet closes');
  });
}
