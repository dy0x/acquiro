import 'package:acquiro/main.dart' show loadEnglishBibleVersions;
import 'package:acquiro/models/language.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/data/bible_repository.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/settings_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('settings select, reorder and remove translations', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSettingsSheet(context),
                child: const Text('Settings'),
              ),
            ),
          ),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.text('Settings')),
    );
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Languages & versions').hitTestable(),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Languages & versions'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Berean Standard Bible'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Berean Standard Bible'));
    await tester.pumpAndSettle();
    expect(container.read(englishBibleVersionsProvider), [
      EnglishBibleVersion.kjv,
      EnglishBibleVersion.bsb,
    ]);
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorderItem!(4, 0);
    await tester.pumpAndSettle();
    expect(container.read(englishBibleVersionsProvider), [
      EnglishBibleVersion.bsb,
      EnglishBibleVersion.kjv,
    ]);
    await tester.scrollUntilVisible(
      find.text('King James Version'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('King James Version'));
    await tester.pumpAndSettle();
    expect(container.read(englishBibleVersionsProvider), [
      EnglishBibleVersion.bsb,
    ]);
    await tester.scrollUntilVisible(
      find.text('Berean Standard Bible'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Berean Standard Bible'));
    await tester.pumpAndSettle();
    expect(container.read(englishBibleVersionsProvider), [
      EnglishBibleVersion.bsb,
    ]);
  });

  test(
    'repository loads Chinese and every selected local translation',
    () async {
      final container = ProviderContainer(
        overrides: [
          englishBibleVersionsProvider.overrideWith(
            (ref) => [EnglishBibleVersion.bsb, EnglishBibleVersion.kjv],
          ),
        ],
      );
      addTearDown(container.dispose);
      final repository = await container.read(bibleRepositoryProvider.future);
      expect(repository.books(BibleLanguage.chinese).length, 66);
      expect(repository.books(BibleLanguage.englishBsb).length, 66);
      expect(repository.books(BibleLanguage.englishKjv).length, 66);
      expect(
        repository
            .bookByAbbr('Gen', BibleLanguage.englishBsb)!
            .chapter(1)
            .first
            .text,
        'In the beginning God created the heavens and the earth.',
      );
      expect(
        repository
            .bookByAbbr('Gen', BibleLanguage.englishKjv)!
            .chapter(1)
            .first
            .text,
        'In the beginning God created the heaven and the earth.',
      );
    },
  );

  test('migrates the existing single translation preference', () async {
    SharedPreferences.setMockInitialValues({'englishBibleVersion': 1});
    final prefs = await SharedPreferences.getInstance();
    expect(loadEnglishBibleVersions(prefs), [EnglishBibleVersion.asv]);
  });

  test(
    'restores selection order and discards duplicate or unknown versions',
    () async {
      SharedPreferences.setMockInitialValues({
        'englishBibleVersions': ['bsb', 'unknown', 'kjv', 'bsb'],
      });
      final prefs = await SharedPreferences.getInstance();
      expect(loadEnglishBibleVersions(prefs), [
        EnglishBibleVersion.bsb,
        EnglishBibleVersion.kjv,
      ]);
    },
  );

  test('invalid preferences fall back to a usable translation', () async {
    SharedPreferences.setMockInitialValues({
      'englishBibleVersions': ['unknown'],
      'englishBibleVersion': 999,
    });
    final prefs = await SharedPreferences.getInstance();
    expect(loadEnglishBibleVersions(prefs), [EnglishBibleVersion.kjv]);
  });
}
