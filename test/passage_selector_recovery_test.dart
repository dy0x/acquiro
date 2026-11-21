import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/theme/app_theme.dart';

import 'package:acquiro/data/bible_repository.dart';
import 'package:acquiro/screens/book_list_screen.dart';
import 'package:acquiro/screens/chapter_grid_screen.dart';
import 'package:acquiro/screens/verse_picker_screen.dart';
import 'package:acquiro/screens/reader_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:acquiro/widgets/platform_skin.dart';
import 'package:flutter_test/flutter_test.dart';

class _ControlledBible extends BibleNotifier {
  final Future<BibleRepository> Function() load;
  _ControlledBible(this.load);
  @override
  Future<BibleRepository> build() => load();
}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final screen in <Widget>[
      const BookListScreen(),
      const ChapterGridScreen(bookAbbr: 'Gen'),
      const VersePicker(bookAbbr: 'Gen', chapter: 1),
      const ReaderScreen(bookAbbr: 'Gen', chapter: 1),
    ]) {
      testWidgets(
        '${screen.runtimeType} retains back navigation during retry on $platform',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          var attempts = 0;
          final pending = Completer<BibleRepository>();
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                bibleRepositoryProvider.overrideWith(
                  () => _ControlledBible(() {
                    attempts++;
                    if (attempts == 1) {
                      return Future.error(StateError('private details'));
                    }
                    return pending.future;
                  }),
                ),
              ],
              child: MaterialApp(
                theme: buildTheme(AppThemeMode.light),
                home: Builder(
                  builder: (context) {
                    return TextButton(
                      onPressed: () => Navigator.of(
                        context,
                      ).push(MaterialPageRoute<void>(builder: (_) => screen)),
                      child: const Text('Choose passage'),
                    );
                  },
                ),
              ),
            ),
          );
          await tester.tap(find.text('Choose passage'));
          await tester.pumpAndSettle();
          expect(find.text('Could not load the Bible.'), findsOneWidget);
          expect(find.textContaining('private details'), findsNothing);
          expect(find.byType(BackButton), findsOneWidget);
          expect(attempts, 1);
          await tester.tap(find.text('Retry'));
          await tester.pump();
          await tester.pump();
          expect(attempts, 2);
          expect(find.byType(SkinSpinner), findsOneWidget);
          expect(find.byType(BackButton), findsOneWidget);
          pending.complete(await BibleRepository.load(languages: {}));
          await tester.pumpAndSettle();
          expect(find.byType(SkinSpinner), findsNothing);
          expect(find.byType(BackButton), findsOneWidget);
          await tester.tap(find.byType(BackButton));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('Choose passage'), findsOneWidget);
        },
      );
    }
  }
}
