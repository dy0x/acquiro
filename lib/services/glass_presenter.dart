import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

// Slice 4 proof of concept (disposable): asks iOS to present alerts and
// menus through the `acquiro/presenter` channel. Other platforms fall back to
// Flutter's own dialog and menu.

enum PresenterActionStyle {
  normal('default'),
  cancel('cancel'),
  destructive('destructive');

  final String wire;
  const PresenterActionStyle(this.wire);
}

class PresenterAction {
  final String id;
  final String title;
  final PresenterActionStyle style;

  const PresenterAction({
    required this.id,
    required this.title,
    this.style = PresenterActionStyle.normal,
  });

  Map<String, Object> toMap() => {
    'id': id,
    'title': title,
    'style': style.wire,
  };
}

class AlertRequest {
  final String title;
  final String message;
  final List<PresenterAction> actions;
  final bool dark;
  final int tint;

  const AlertRequest({
    required this.title,
    required this.message,
    required this.actions,
    required this.dark,
    required this.tint,
  });

  Map<String, Object> toMap() => {
    'title': title,
    'message': message,
    'actions': [for (final a in actions) a.toMap()],
    'dark': dark,
    'tint': tint,
  };
}

class PresenterMenuItem {
  final String id;
  final String title;
  final String? symbol;
  final bool selected;
  final bool destructive;

  const PresenterMenuItem({
    required this.id,
    required this.title,
    this.symbol,
    this.selected = false,
    this.destructive = false,
  });

  Map<String, Object> toMap() => {
    'id': id,
    'title': title,
    'symbol': ?symbol,
    'selected': selected,
    'destructive': destructive,
  };
}

class MenuRequest {
  /// In logical points, relative to the window.
  final Rect anchor;
  final List<PresenterMenuItem> items;
  final bool dark;
  final int tint;

  const MenuRequest({
    required this.anchor,
    required this.items,
    required this.dark,
    required this.tint,
  });

  Map<String, Object> toMap() => {
    'anchor': {
      'x': anchor.left,
      'y': anchor.top,
      'width': anchor.width,
      'height': anchor.height,
    },
    'items': [for (final i in items) i.toMap()],
    'dark': dark,
    'tint': tint,
  };
}

/// What a presentation returned: a chosen id, a cancel, or an error.
sealed class PresenterResult {
  /// Extra text from the presenter, for the proof screen's log.
  final String? detail;

  const PresenterResult({this.detail});

  factory PresenterResult.fromMap(Map<Object?, Object?>? map) {
    final detail = [
      if (map?['detail'] case final String d) d,
      if (map?['openedVia'] case final String via) 'opened via $via',
    ].join('; ');
    final note = detail.isEmpty ? null : detail;
    return switch (map) {
      {'error': final String code} => PresenterError(code, detail: note),
      {'id': final String id} => PresenterChosen(id, detail: note),
      {'cancelled': true} => PresenterCancelled(detail: note),
      _ => PresenterError('malformed', detail: '$map'),
    };
  }

  Map<String, Object> toMap();
}

class PresenterChosen extends PresenterResult {
  final String id;
  const PresenterChosen(this.id, {super.detail});

  @override
  Map<String, Object> toMap() => {'id': id, 'detail': ?detail};

  @override
  String toString() => 'chose "$id"${detail == null ? '' : ' ($detail)'}';
}

class PresenterCancelled extends PresenterResult {
  const PresenterCancelled({super.detail});

  @override
  Map<String, Object> toMap() => {'cancelled': true, 'detail': ?detail};

  @override
  String toString() => 'cancelled${detail == null ? '' : ' ($detail)'}';
}

class PresenterError extends PresenterResult {
  final String code;
  const PresenterError(this.code, {super.detail});

  @override
  Map<String, Object> toMap() => {'error': code, 'detail': ?detail};

  @override
  String toString() => 'error "$code"${detail == null ? '' : ' ($detail)'}';
}

class GlassPresenter {
  static const _channel = MethodChannel('acquiro/presenter');

  const GlassPresenter();

  bool get _native => defaultTargetPlatform == TargetPlatform.iOS;

  Future<PresenterResult> showAlert(
    BuildContext context,
    AlertRequest request,
  ) async {
    if (!_native) return _fallbackAlert(context, request);
    return _invoke('showAlert', request.toMap());
  }

  Future<PresenterResult> showMenuAtAnchor(
    BuildContext context,
    MenuRequest request,
  ) async {
    if (!_native) return _fallbackMenu(context, request);
    return _invoke('showMenuAtAnchor', request.toMap());
  }

  /// Dismisses a visible alert or menu. Returns what it found, for logging.
  Future<String> dismissCurrent() async {
    if (!_native) return 'not supported on this platform';
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>(
        'dismissCurrent',
      );
      return 'dismissed: ${map?['dismissed']}, what: ${map?['what']}';
    } on PlatformException catch (e) {
      return 'error ${e.code}: ${e.message}';
    }
  }

  Future<PresenterResult> _invoke(
    String method,
    Map<String, Object> args,
  ) async {
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>(
        method,
        args,
      );
      return PresenterResult.fromMap(map);
    } on PlatformException catch (e) {
      return PresenterError(e.code, detail: e.message);
    } on MissingPluginException catch (e) {
      return PresenterError('missing-plugin', detail: e.message);
    }
  }

  Future<PresenterResult> _fallbackAlert(
    BuildContext context,
    AlertRequest request,
  ) async {
    final id = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: Text(request.title),
        content: Text(request.message),
        actions: [
          for (final action in request.actions)
            TextButton(
              onPressed: () => Navigator.of(context).pop(action.id),
              style: action.style == PresenterActionStyle.destructive
                  ? TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    )
                  : null,
              child: Text(action.title),
            ),
        ],
      ),
    );
    return id == null ? const PresenterCancelled() : PresenterChosen(id);
  }

  Future<PresenterResult> _fallbackMenu(
    BuildContext context,
    MenuRequest request,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final id = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        request.anchor,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final item in request.items)
          CheckedPopupMenuItem(
            value: item.id,
            checked: item.selected,
            child: Text(item.title),
          ),
      ],
    );
    return id == null ? const PresenterCancelled() : PresenterChosen(id);
  }
}
