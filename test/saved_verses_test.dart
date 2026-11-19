import 'dart:convert';

import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/data/saved_verses_provider.dart';
import 'package:acquiro/main.dart';
import 'package:acquiro/models/language.dart';
import 'package:acquiro/models/saved_verse.dart';
import 'package:acquiro/screens/more_screen.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const first = SavedVerse(bookAbbr: 'GEN', chapter: 1, verse: 1, text: '原文');
const second = SavedVerse(
  bookAbbr: 'GEN',
  chapter: 1,
  verse: 2,
  text: 'Second',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'save, language change, remove and restore survive new containers',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      ProviderContainer launch() => ProviderContainer(
        overrides: [
          savedVersesProvider.overrideWith(
            () => SavedVersesNotifier(loadSavedVerses(prefs)),
          ),
        ],
        observers: [PrefsObserver(prefs)],
      );
      var container = launch();
      final notifier = container.read(savedVersesProvider.notifier);
      notifier.toggle(first);
      notifier.toggle(second);
      container.read(targetLanguageProvider.notifier).state =
          TargetLanguage.latin;
      expect(container.read(savedVersesProvider).first.text, '原文');
      container.dispose();
      container = launch();
      expect(container.read(savedVersesProvider), [first, second]);
      expect(container.read(savedVersesProvider).first.text, '原文');
      final restoredNotifier = container.read(savedVersesProvider.notifier);
      final index = restoredNotifier.remove(first);
      container.dispose();
      container = launch();
      expect(container.read(savedVersesProvider), [second]);
      container.read(savedVersesProvider.notifier).restore(first, index);
      container.dispose();
      container = launch();
      expect(container.read(savedVersesProvider), [first, second]);
      container.dispose();
    },
  );

  test('Undo keeps position and does not overwrite a verse saved again', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(savedVersesProvider.notifier);
    notifier.toggle(first);
    notifier.toggle(second);
    final index = notifier.remove(first);
    notifier.restore(first, index);
    expect(container.read(savedVersesProvider), [first, second]);
    notifier.remove(first);
    const replacement = SavedVerse(
      bookAbbr: 'GEN',
      chapter: 1,
      verse: 1,
      text: 'New explicit save',
    );
    notifier.toggle(replacement);
    notifier.restore(first, index);
    expect(container.read(savedVersesProvider).length, 2);
    expect(container.read(savedVersesProvider).last.text, 'New explicit save');
  });

  test('bad stored entries are skipped without losing valid items', () async {
    SharedPreferences.setMockInitialValues({
      'savedVerses': jsonEncode([
        first.toJson(),
        null,
        {'chapter': -1},
        second.toJson(),
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    expect(loadSavedVerses(prefs), [first, second]);
    await prefs.setString('savedVerses', '{broken');
    expect(loadSavedVerses(prefs), isEmpty);
  });

  testWidgets('empty library opens and live removal offers Undo', (
    tester,
  ) async {
    final container = ProviderContainer();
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
    await tester.pumpAndSettle();
    expect(
      find.text('No saved verses yet. Hold a verse, then choose Save verse.'),
      findsOneWidget,
    );
    container.read(savedVersesProvider.notifier).toggle(first);
    await tester.pumpAndSettle();
    expect(find.text('原文'), findsOneWidget);
    await tester.tap(find.byIcon(CupertinoIcons.minus_circle));
    await tester.pumpAndSettle();
    expect(find.text('原文'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('原文'), findsOneWidget);
    await tester.drag(find.byType(Dismissible), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('原文'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
