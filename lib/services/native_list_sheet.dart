import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glass_presenter.dart';

// Asks iOS to present a SwiftUI list sheet through the `acquiro/native-sheet`
// channel. Call sites keep their Flutter sheet for other platforms.

/// Whether a call site shows [NativeListSheet] instead of its Flutter sheet.
bool get useNativeSheets => defaultTargetPlatform == TargetPlatform.iOS;

class NativeListRow {
  final String id;
  final String title;
  final String? subtitle;
  final bool checked;
  final bool deletable;

  /// Tapping the row closes the sheet and returns [NativeListSelected].
  final bool tappable;

  const NativeListRow({
    required this.id,
    required this.title,
    this.subtitle,
    this.checked = false,
    this.deletable = false,
    this.tappable = false,
  });

  Map<String, Object> toMap() => {
    'id': id,
    'title': title,
    'subtitle': ?subtitle,
    'checked': checked,
    'deletable': deletable,
    'tappable': tappable,
  };
}

/// How the sheet closed: a tapped row, Done or a swipe down, or an error.
sealed class NativeListResult {
  const NativeListResult();

  factory NativeListResult.fromMap(Map<Object?, Object?>? map) => switch (map) {
    {'action': 'select', 'id': final String id} => NativeListSelected(id),
    {'action': 'dismissed'} => const NativeListDismissed(),
    {'error': final String code} => NativeListFailed(code),
    _ => NativeListFailed('malformed'),
  };
}

final class NativeListSelected extends NativeListResult {
  final String id;
  const NativeListSelected(this.id);
}

final class NativeListDismissed extends NativeListResult {
  const NativeListDismissed();
}

/// `busy` while another sheet is open; `present-failed` if iOS did not show it.
final class NativeListFailed extends NativeListResult {
  final String code;
  const NativeListFailed(this.code);
}

abstract final class NativeListSheet {
  static const _channel = MethodChannel('acquiro/native-sheet');
  static bool _open = false;

  /// Shows [rows] and completes when the sheet closes. Swiping a row away
  /// calls [onDelete] at once and offers Undo, which calls [onUndo]; push the
  /// changed rows back with [update].
  static Future<NativeListResult> show(
    BuildContext context, {
    required String title,
    required List<NativeListRow> rows,
    String? emptyText,
    int? subtitleLines,
    bool allowLarge = true,
    ValueChanged<String>? onDelete,
    ValueChanged<String>? onUndo,
  }) async {
    if (_open) return const NativeListFailed('busy');
    _open = true;
    _channel.setMethodCallHandler((call) async {
      final id = (call.arguments as Map)['id'] as String;
      (call.method == 'delete' ? onDelete : onUndo)?.call(id);
    });
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>('show', {
        'title': title,
        'rows': [for (final row in rows) row.toMap()],
        'emptyText': ?emptyText,
        'subtitleLines': ?subtitleLines,
        'large': allowLarge,
        ...GlassTheme.of(context).toMap(),
        ...GlassSheetColors.of(context).toMap(),
      });
      return NativeListResult.fromMap(map);
    } on PlatformException catch (e) {
      return NativeListFailed(e.code);
    } finally {
      _open = false;
      _channel.setMethodCallHandler(null);
    }
  }

  /// Replaces the rows of the open sheet.
  static Future<void> update(List<NativeListRow> rows) =>
      _channel.invokeMethod('update', {
        'rows': [for (final row in rows) row.toMap()],
      });
}
