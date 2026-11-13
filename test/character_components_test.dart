import 'dart:io';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/services/character_components.dart';
import 'package:acquiro/widgets/character_components_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('selection uses scalars, preserves order and repeated characters', () {
    expect(selectedHan('神，𠀀神A'), ['神', '𠀀', '神']);
  });
  test(
    'validates nested, ternary and partial trees without inventing parts',
    () {
      expect(CharacterParts.parse('木', '⿰木⿱日月')!.parts, ['木', '日', '月']);
      expect(CharacterParts.parse('木', '⿲木木木')!.parts.length, 3);
      expect(CharacterParts.parse('木', '⿰木？')!.partial, isTrue);
      expect(CharacterParts.parse('木', '⿰木𠀀')!.parts.last, '𠀀');
      for (final ids in ['', '？', '⿰木', '⿰木木木', '&CDP;', '⿼木木']) {
        expect(CharacterParts.parse('木', ids), isNull, reason: ids);
      }
    },
  );
  final source = File(
    'assets/data/character_components/dictionary.txt',
  ).readAsStringSync();
  final data = CharacterComponents.parse(source);
  test('pinned real data distinguishes variants and missing records', () {
    expect(data.lookup('神')!.parts, ['礻', '申']);
    expect(data.lookup('语')!.parts, ['讠', '吾']);
    expect(data.lookup('語')!.parts, ['言', '吾']);
    expect(data.lookup('𠀀'), isNull);
    expect(data.lookup('人'), isNull);
    expect(data.radical('人'), '人');
  });
  testWidgets('unknown-only decomposition shows an unavailable message', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          characterComponentsProvider.overrideWith((ref) async => data),
        ],
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: const Scaffold(body: CharacterComponentsView(text: '面')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Component breakdown unavailable.'), findsOneWidget);
    expect(find.text('？'), findsNothing);
    expect(find.text('Dictionary radical: 面'), findsOneWidget);
  });
  testWidgets('shows selected Han, unavailable data and provenance', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          characterComponentsProvider.overrideWith((ref) async => data),
        ],
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: Scaffold(
            body: CharacterComponentsView(text: '神𠀀', wordGlosses: ['God']),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Word meaning'), findsOneWidget);
    expect(find.text('God'), findsOneWidget);
    expect(find.text('神'), findsOneWidget);
    expect(find.text('礻 · radical'), findsOneWidget);
    expect(find.text('申'), findsOneWidget);
    await tester.tap(find.text('礻 · radical'));
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('Standalone dictionary entry'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(
      find.text('Components unavailable in this dataset.'),
      findsOneWidget,
    );
    expect(find.textContaining('Structure:'), findsNothing);
    expect(find.textContaining('Source & licenses'), findsNothing);
  });
}
