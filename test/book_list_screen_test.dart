import 'package:acquiro/data/bible_repository.dart';
import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/screens/book_list_screen.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/platform_skin.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _LoadedBible extends BibleNotifier {
  final BibleRepository bible;
  _LoadedBible(this.bible);

  @override
  Future<BibleRepository> build() async => bible;
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('book rows are full width with hairlines on $platform', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final bible = await tester.runAsync(
        () => BibleRepository.load(languages: {BibleLanguage.chinese}),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bibleRepositoryProvider.overrideWith(() => _LoadedBible(bible!)),
          ],
          child: MaterialApp(
            theme: buildTheme(AppThemeMode.light),
            home: const BookListScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SkinGroup), findsNothing);
      expect(find.text('OLD TESTAMENT'), findsOneWidget);
      expect(find.byType(SkinIconButton), findsOneWidget);
      final rows = find.descendant(
        of: find.byType(ListView),
        matching: find.byWidgetPredicate((widget) {
          if (widget is! Container || widget.decoration is! BoxDecoration) {
            return false;
          }
          final border = (widget.decoration! as BoxDecoration).border;
          return border is Border && border.bottom.width == 0.5;
        }),
      );
      expect(rows, findsWidgets);
      final size = tester.getSize(rows.first);
      expect(size.width, tester.getSize(find.byType(ListView)).width);
      expect(size.height, greaterThanOrEqualTo(44));
    });
  }
}
