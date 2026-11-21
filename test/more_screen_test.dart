import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/screens/more_screen.dart';
import 'package:acquiro/screens/privacy_policy_screen.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets(
    'More hides temporary controls and opens bundled privacy policy',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/more',
        routes: [
          GoRoute(
            path: '/more',
            builder: (context, state) => const MoreScreen(),
            routes: [
              GoRoute(
                path: 'privacy',
                builder: (context, state) => const PrivacyPolicyScreen(),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            theme: buildTheme(AppThemeMode.light),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Acquiro app icon'), findsOneWidget);
      expect(find.text('Donate'), findsNothing);
      expect(find.text('Premium Features'), findsNothing);
      await tester.scrollUntilVisible(find.text('Privacy Policy'), 250);
      expect(find.text('Donate'), findsNothing);
      expect(find.text('Premium Features'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(find.text('Acquiro Privacy Policy'), findsOneWidget);
      expect(find.text('Effective date: 12 November 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
