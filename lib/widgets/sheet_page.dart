import 'package:material_ui/material_ui.dart';

/// A router page shown as a tall rounded sheet, so pickers match the other
/// sheets in the app and close with a downward swipe.
class SheetPage<T> extends Page<T> {
  final Widget child;

  const SheetPage({super.key, required this.child});

  @override
  Route<T> createRoute(BuildContext context) => ModalBottomSheetRoute<T>(
    settings: this,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) =>
        FractionallySizedBox(heightFactor: 0.94, child: child),
  );
}
