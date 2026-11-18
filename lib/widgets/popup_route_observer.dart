import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// How many sheets, dialogs and action sheets are open across the app's
/// navigators.
///
/// Native UIKit controls (the tab bar and glass buttons) are drawn by iOS,
/// so they can show through Flutter popups. They hide while this is above 0.
final popupRouteDepth = ValueNotifier<int>(0);

/// Counts [PopupRoute]s on one navigator. Give each navigator its own
/// instance, because an observer can only watch one navigator.
class PopupRouteObserver extends NavigatorObserver {
  void _change(Route<dynamic>? route, int delta) {
    if (route is! PopupRoute) return;
    void apply() =>
        popupRouteDepth.value = math.max(0, popupRouteDepth.value + delta);
    // Listeners rebuild widgets, which is not allowed mid-build.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _change(route, 1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _change(route, -1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _change(route, -1);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _change(oldRoute, -1);
    _change(newRoute, 1);
  }
}
