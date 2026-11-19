import 'package:acquiro/widgets/sheet_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('a sheet route returns its result to the caller', (tester) async {
    (String, int)? picked;
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () async =>
                  picked = await context.push<(String, int)>('/sheet'),
              child: const Text('Open'),
            ),
          ),
          routes: [
            GoRoute(
              path: 'sheet',
              pageBuilder: (_, state) => SheetPage(
                key: state.pageKey,
                child: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => context.pop(('Gen', 3)),
                    child: const Text('Pick'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    expect(picked, ('Gen', 3));
    expect(find.byType(BottomSheet), findsNothing);
  });
  testWidgets('sheet retains its height and dismisses with a downward swipe', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                const SheetPage<void>(
                  child: SizedBox.expand(child: Text('Sheet content')),
                ).createRoute(context),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final fraction = tester.widget<FractionallySizedBox>(
      find.byType(FractionallySizedBox),
    );
    expect(fraction.heightFactor, 0.94);
    await tester.fling(find.text('Sheet content'), const Offset(0, 600), 1200);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });
}
