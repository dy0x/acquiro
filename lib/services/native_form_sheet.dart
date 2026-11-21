import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glass_presenter.dart';

// Asks iOS to present a SwiftUI settings form through the
// `acquiro/native-form-sheet` channel. Flutter owns every value: the sheet
// reports each edit as an event, and Flutter pushes the new rows back with
// [NativeFormSheet.update]. Call sites keep their Flutter sheet for other
// platforms (see `useNativeSheets`).

/// One row of a [NativeFormSection]. [id] comes back in events.
sealed class NativeFormRow {
  final String id;
  final String title;
  final String? subtitle;

  /// An SF Symbol name shown before [title].
  final String? symbol;

  const NativeFormRow({
    required this.id,
    required this.title,
    this.subtitle,
    this.symbol,
  });

  String get type;

  Map<String, Object> toMap() => {
    'type': type,
    'id': id,
    'title': title,
    'subtitle': ?subtitle,
    'symbol': ?symbol,
    ..._fields(),
  };

  Map<String, Object> _fields();
}

class NativeFormOption {
  final String id;
  final String title;
  const NativeFormOption(this.id, this.title);

  Map<String, Object> toMap() => {'id': id, 'title': title};
}

/// A pop-up menu. Choosing an option sends a [NativeFormChanged] with the
/// option's id as a [String].
final class NativeFormMenu extends NativeFormRow {
  final List<NativeFormOption> options;
  final String selected;

  const NativeFormMenu({
    required super.id,
    required super.title,
    super.subtitle,
    super.symbol,
    required this.options,
    required this.selected,
  });

  @override
  String get type => 'menu';

  @override
  Map<String, Object> _fields() => {
    'options': [for (final option in options) option.toMap()],
    'selected': selected,
  };
}

/// A stepper between [min] and [max]. Each step sends a [NativeFormChanged]
/// with the new value as an [int].
final class NativeFormStepper extends NativeFormRow {
  final int value;
  final int min;
  final int max;
  final int step;

  const NativeFormStepper({
    required super.id,
    required super.title,
    super.subtitle,
    super.symbol,
    required this.value,
    required this.min,
    required this.max,
    this.step = 1,
  }) : assert(min <= value && value <= max);

  @override
  String get type => 'stepper';

  @override
  Map<String, Object> _fields() => {
    'value': value,
    'min': min,
    'max': max,
    'step': step,
  };
}

/// A switch. Flipping it sends a [NativeFormChanged] with a [bool].
final class NativeFormToggle extends NativeFormRow {
  final bool value;

  const NativeFormToggle({
    required super.id,
    required super.title,
    super.subtitle,
    super.symbol,
    required this.value,
  });

  @override
  String get type => 'toggle';

  @override
  Map<String, Object> _fields() => {'value': value};
}

/// Read-only status text, with a spinner while [busy] and error colouring
/// when [error]. An [actionTitle] adds a button that sends
/// [NativeFormAction]; it is disabled while [busy].
final class NativeFormStatus extends NativeFormRow {
  final bool busy;
  final bool error;
  final String? actionTitle;

  const NativeFormStatus({
    required super.id,
    required super.title,
    super.subtitle,
    super.symbol,
    this.busy = false,
    this.error = false,
    this.actionTitle,
  });

  @override
  String get type => 'status';

  @override
  Map<String, Object> _fields() => {
    'busy': busy,
    'error': error,
    'actionTitle': ?actionTitle,
  };
}

class NativeFormSection {
  final String? header;
  final String? footer;
  final List<NativeFormRow> rows;

  const NativeFormSection({this.header, this.footer, required this.rows});

  Map<String, Object> toMap() => {
    'header': ?header,
    'footer': ?footer,
    'rows': [for (final row in rows) row.toMap()],
  };
}

/// Something the person did while the sheet is open.
sealed class NativeFormEvent {
  final String id;
  const NativeFormEvent(this.id);

  /// Reads an event sent by the Swift sheet, or null if it is not one.
  static NativeFormEvent? fromCall(String method, Object? arguments) =>
      switch ((method, arguments)) {
        ('changed', {'id': final String id, 'value': final Object value})
            when value is String || value is int || value is bool =>
          NativeFormChanged(id, value),
        ('action', {'id': final String id}) => NativeFormAction(id),
        _ => null,
      };
}

/// A menu, stepper or toggle changed. [value] is a [String], [int] or [bool]
/// to match the row.
final class NativeFormChanged extends NativeFormEvent {
  final Object value;
  const NativeFormChanged(super.id, this.value);
}

/// A status row's button was tapped.
final class NativeFormAction extends NativeFormEvent {
  const NativeFormAction(super.id);
}

/// How the sheet closed: Done or a swipe down, or an error.
sealed class NativeFormResult {
  const NativeFormResult();

  factory NativeFormResult.fromMap(Map<Object?, Object?>? map) => switch (map) {
    {'action': 'dismissed'} => const NativeFormDismissed(),
    {'error': final String code} => NativeFormFailed(code),
    _ => const NativeFormFailed('malformed'),
  };
}

final class NativeFormDismissed extends NativeFormResult {
  const NativeFormDismissed();
}

/// `busy` while another form sheet is open; `present-failed` if iOS did not
/// show it.
final class NativeFormFailed extends NativeFormResult {
  final String code;
  const NativeFormFailed(this.code);
}

abstract final class NativeFormSheet {
  static const _channel = MethodChannel('acquiro/native-form-sheet');
  static bool _open = false;

  /// Shows [sections] and completes when the sheet closes. Each edit calls
  /// [onEvent]; push the resulting rows back with [update].
  static Future<NativeFormResult> show(
    BuildContext context, {
    required String title,
    required List<NativeFormSection> sections,
    required ValueChanged<NativeFormEvent> onEvent,
    bool allowLarge = true,
  }) async {
    if (_open) return const NativeFormFailed('busy');
    _open = true;
    _channel.setMethodCallHandler((call) async {
      final event = NativeFormEvent.fromCall(call.method, call.arguments);
      if (event != null) onEvent(event);
    });
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>('show', {
        'title': title,
        'sections': [for (final section in sections) section.toMap()],
        'large': allowLarge,
        ...GlassTheme.of(context).toMap(),
        ...GlassSheetColors.of(context).toMap(),
      });
      return NativeFormResult.fromMap(map);
    } on PlatformException catch (e) {
      return NativeFormFailed(e.code);
    } finally {
      _open = false;
      _channel.setMethodCallHandler(null);
    }
  }

  /// Replaces the sections of the open sheet. Does nothing once it closes.
  static Future<void> update(List<NativeFormSection> sections) async {
    if (!_open) return;
    await _channel.invokeMethod('update', {
      'sections': [for (final section in sections) section.toMap()],
    });
  }
}
