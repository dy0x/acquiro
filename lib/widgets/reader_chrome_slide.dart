import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final readerChromeVisibleProvider = StateProvider<bool>((ref) => true);

class ReaderChromeSlide extends StatelessWidget {
  final bool hidden;
  final Widget child;

  const ReaderChromeSlide({
    super.key,
    required this.hidden,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      excluding: hidden,
      child: IgnorePointer(
        ignoring: hidden,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(
            0,
            hidden ? MediaQuery.viewPaddingOf(context).bottom + 150 : 0,
            0,
          ),
          child: child,
        ),
      ),
    );
  }
}
