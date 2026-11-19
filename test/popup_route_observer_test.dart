import 'package:acquiro/widgets/popup_route_observer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('counts open sheets and dialogs but not pages', (tester) async {
    popupRouteDepth.value = 0;
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [PopupRouteObserver()],
        home: const Scaffold(body: Text('Home')),
      ),
    );

    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('Page')),
    );
    await tester.pumpAndSettle();
    expect(popupRouteDepth.value, 0);

    showModalBottomSheet<void>(
      context: navigator.currentContext!,
      builder: (_) => const Text('Sheet'),
    );
    await tester.pumpAndSettle();
    expect(popupRouteDepth.value, 1);

    showDialog<void>(
      context: navigator.currentContext!,
      builder: (_) => const Text('Dialog'),
    );
    await tester.pumpAndSettle();
    expect(popupRouteDepth.value, 2);

    navigator.currentState!.pop();
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(popupRouteDepth.value, 0);
  });
}
