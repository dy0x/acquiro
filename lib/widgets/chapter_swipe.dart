import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

class ChapterSwipe extends StatelessWidget {
  final PageController controller;
  final Widget child;
  final VoidCallback? onSettled;

  const ChapterSwipe({
    super.key,
    required this.controller,
    required this.child,
    this.onSettled,
  });

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      gestures: {
        _ChapterDrag: GestureRecognizerFactoryWithHandlers<_ChapterDrag>(
          _ChapterDrag.new,
          (recognizer) {
            var dragging = false;
            recognizer
              ..onStart = (_) {
                dragging = true;
              }
              ..onUpdate = (details) {
                final position = controller.position;
                controller.jumpTo(
                  (position.pixels - details.delta.dx).clamp(
                    position.minScrollExtent,
                    position.maxScrollExtent,
                  ),
                );
              }
              ..onCancel = () async {
                if (!dragging) return;
                dragging = false;
                await controller.animateToPage(
                  controller.page!.round(),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                );
                onSettled?.call();
              }
              ..onEnd = (details) async {
                dragging = false;
                final page = controller.page!;
                final velocity = details.primaryVelocity ?? 0;
                final target = velocity.abs() > 500
                    ? (velocity < 0 ? page.floor() + 1 : page.ceil() - 1)
                    : page.round();
                final position = controller.position;
                await controller.animateTo(
                  (target * position.viewportDimension).clamp(
                    position.minScrollExtent,
                    position.maxScrollExtent,
                  ),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                );
                onSettled?.call();
              };
          },
        ),
      },
      child: child,
    );
  }
}

class _ChapterDrag extends HorizontalDragGestureRecognizer {
  Offset _movement = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _movement = Offset.zero;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _movement += event.delta;
      if (_movement.dy.abs() > 18 && _movement.dy.abs() >= _movement.dx.abs()) {
        resolve(GestureDisposition.rejected);
      }
    }
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) => _movement.dx.abs() > 36 && _movement.dx.abs() > _movement.dy.abs() * 2;
}
