import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

class ChapterSwipe extends StatelessWidget {
  final PageController controller;
  final Widget child;

  const ChapterSwipe({
    super.key,
    required this.controller,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      gestures: {
        _ChapterDrag: GestureRecognizerFactoryWithHandlers<_ChapterDrag>(
          _ChapterDrag.new,
          (recognizer) {
            recognizer
              ..onUpdate = (details) {
                final position = controller.position;
                controller.jumpTo(
                  (position.pixels - details.delta.dx).clamp(
                    position.minScrollExtent,
                    position.maxScrollExtent,
                  ),
                );
              }
              ..onEnd = (details) {
                final page = controller.page!;
                final velocity = details.primaryVelocity ?? 0;
                final target = velocity.abs() > 500
                    ? (velocity < 0 ? page.floor() + 1 : page.ceil() - 1)
                    : page.round();
                final position = controller.position;
                controller.animateTo(
                  (target * position.viewportDimension).clamp(
                    position.minScrollExtent,
                    position.maxScrollExtent,
                  ),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                );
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
