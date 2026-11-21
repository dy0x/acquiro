import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

// Asks iOS to present alerts and action sheets through the
// `acquiro/presenter` channel. Other platforms get the Flutter versions below.

/// The reading theme as a Glass surface needs it. Sepia counts as light.
class GlassTheme {
  final bool dark;
  final Color tint;

  GlassTheme.of(BuildContext context)
    : dark = Theme.of(context).brightness == Brightness.dark,
      tint = AppColors.of(context).accent;

  Map<String, Object> toMap() => {'dark': dark, 'tint': tint.toARGB32()};
}

/// Solid colours for a native list or form sheet, so it matches a Flutter
/// bottom sheet in the app theme rather than showing glass: the sheet is
/// painted `surface` and its rows sit on the `SkinGroup(onSheet: true)` card.
/// [muted] keeps 4.5:1 on both, which `test/sheet_colors_contrast_test.dart`
/// checks.
class GlassSheetColors {
  final Color background;
  final Color card;
  final Color text;
  final Color muted;

  GlassSheetColors(AppColors colors)
    : background = colors.surface,
      card = colors.divider,
      text = colors.text,
      muted = colors.muted;

  GlassSheetColors.of(BuildContext context) : this(AppColors.of(context));

  Map<String, Object> toMap() => {
    'background': background.toARGB32(),
    'card': card.toARGB32(),
    'text': text.toARGB32(),
    'muted': muted.toARGB32(),
  };
}

enum GlassActionStyle { normal, cancel, destructive }

class GlassAction {
  final String id;
  final String title;
  final GlassActionStyle style;

  const GlassAction(this.id, this.title, {this.style = .normal});

  Map<String, Object> toMap() => {
    'id': id,
    'title': title,
    'style': style.name,
  };
}

/// The content of an alert or an action sheet. UIKit allows at most one
/// cancel action.
class GlassAlert {
  final String? title;
  final String? message;
  final List<GlassAction> actions;

  const GlassAlert({this.title, this.message, required this.actions});

  Map<String, Object> toMap() => {
    'title': ?title,
    'message': ?message,
    'actions': [for (final action in actions) action.toMap()],
  };
}

/// What a presentation returned: a chosen action, a cancel, or an error.
sealed class GlassResult {
  const GlassResult();

  factory GlassResult.fromMap(Map<Object?, Object?>? map) => switch (map) {
    {'id': final String id} => GlassChosen(id),
    {'cancelled': true} => const GlassCancelled(),
    _ => GlassFailed('malformed', '$map'),
  };
}

final class GlassChosen extends GlassResult {
  final String id;
  const GlassChosen(this.id);
}

/// Dismissed without choosing an action, by [GlassPresenter.dismissCurrent]
/// or, off iOS, by tapping outside.
final class GlassCancelled extends GlassResult {
  const GlassCancelled();
}

/// `busy` while another presentation is open; `present-failed` if iOS did
/// not show it.
final class GlassFailed extends GlassResult {
  final String code;
  final String? detail;
  const GlassFailed(this.code, [this.detail]);
}

abstract final class GlassPresenter {
  static const _channel = MethodChannel('acquiro/presenter');
  static Route<String>? _fallback;

  static bool get _native => defaultTargetPlatform == TargetPlatform.iOS;

  static Future<GlassResult> showAlert(BuildContext context, GlassAlert alert) {
    if (_native) return _invoke(context, 'showAlert', alert);
    return _push(
      context,
      DialogRoute(
        context: context,
        builder: (context) => AlertDialog.adaptive(
          title: alert.title == null ? null : Text(alert.title!),
          content: alert.message == null ? null : Text(alert.message!),
          actions: [
            for (final action in alert.actions)
              TextButton(
                onPressed: () => Navigator.pop(context, action.id),
                style: TextButton.styleFrom(
                  foregroundColor: _actionColor(context, action),
                ),
                child: Text(action.title),
              ),
          ],
        ),
      ),
    );
  }

  static Future<GlassResult> showActionSheet(
    BuildContext context,
    GlassAlert alert,
  ) {
    if (_native) return _invoke(context, 'showActionSheet', alert);
    return _push(
      context,
      ModalBottomSheetRoute(
        isScrollControlled: false,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              if (alert.title != null || alert.message != null)
                ListTile(
                  title: alert.title == null ? null : Text(alert.title!),
                  subtitle: alert.message == null ? null : Text(alert.message!),
                ),
              for (final action in alert.actions)
                ListTile(
                  title: Text(action.title),
                  textColor: _actionColor(context, action),
                  onTap: () => Navigator.pop(context, action.id),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Closes the open alert or action sheet, which then returns
  /// [GlassCancelled]. Does nothing if none is open.
  static Future<void> dismissCurrent() async {
    if (_native) return _channel.invokeMethod<void>('dismissCurrent');
    final route = _fallback;
    route?.navigator?.removeRoute(route);
  }

  static Future<GlassResult> _invoke(
    BuildContext context,
    String method,
    GlassAlert alert,
  ) async {
    assert(
      alert.actions.where((a) => a.style == .cancel).length <= 1,
      'UIKit allows at most one cancel action',
    );
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>(method, {
        ...alert.toMap(),
        ...GlassTheme.of(context).toMap(),
      });
      return GlassResult.fromMap(map);
    } on PlatformException catch (e) {
      return GlassFailed(e.code, e.message);
    }
  }

  static Future<GlassResult> _push(
    BuildContext context,
    Route<String> route,
  ) async {
    if (_fallback != null) return const GlassFailed('busy');
    _fallback = route;
    try {
      final id = await Navigator.of(context, rootNavigator: true).push(route);
      return id == null ? const GlassCancelled() : GlassChosen(id);
    } finally {
      _fallback = null;
    }
  }

  static Color? _actionColor(BuildContext context, GlassAction action) =>
      action.style == .destructive ? Theme.of(context).colorScheme.error : null;
}
