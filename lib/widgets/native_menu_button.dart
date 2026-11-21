import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/glass_presenter.dart';

class NativeMenuItem<T> {
  final T value;
  final String label;

  /// An SF Symbol name, shown in the iOS menu only.
  final String? symbol;

  const NativeMenuItem(this.value, this.label, {this.symbol});

  Map<String, Object> toMap({required String id, required bool selected}) => {
    'id': id,
    'title': label,
    'symbol': ?symbol,
    'selected': selected,
  };
}

/// Shows the selected item; tapping it opens a menu of [items]. On iOS it is
/// a UIKit button with a UIMenu, so it gets Liquid Glass; elsewhere a Material
/// dropdown. It fills the available width, so give it a bounded one.
///
/// Unlike other Glass surfaces it stays in the tree while popups are open,
/// because it is meant to work inside sheets.
class NativeMenuButton<T> extends StatefulWidget {
  final List<NativeMenuItem<T>> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool enabled;

  /// What the button chooses, for accessibility, such as "Voice".
  final String label;

  const NativeMenuButton({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    required this.label,
    this.enabled = true,
  });

  @override
  State<NativeMenuButton<T>> createState() => _NativeMenuButtonState<T>();
}

class _NativeMenuButtonState<T> extends State<NativeMenuButton<T>> {
  MethodChannel? _channel;

  Map<String, Object> get _configuration => {
    'label': widget.label,
    'enabled': widget.enabled,
    'items': [
      for (final (i, item) in widget.items.indexed)
        item.toMap(id: '$i', selected: item.value == widget.selected),
    ],
    ...GlassTheme.of(context).toMap(),
  };

  @override
  void didUpdateWidget(NativeMenuButton<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _channel?.invokeMethod<void>('update', _configuration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _channel?.invokeMethod<void>('update', _configuration);
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return Semantics(
        label: widget.label,
        child: DropdownButton<T>(
          value: widget.selected,
          isExpanded: true,
          items: [
            for (final item in widget.items)
              DropdownMenuItem(value: item.value, child: Text(item.label)),
          ],
          onChanged: widget.enabled
              ? (value) {
                  if (value != null) widget.onSelected(value);
                }
              : null,
        ),
      );
    }
    // Body text plus the capsule's padding, and never under 44 pt.
    final height = math.max(
      44.0,
      MediaQuery.textScalerOf(context).scale(17) + 24,
    );
    return SizedBox(
      height: height,
      width: double.infinity,
      child: UiKitView(
        viewType: 'acquiro/menu-button',
        creationParams: _configuration,
        creationParamsCodec: const StandardMessageCodec(),
        // The button gets touches at once, instead of after a sheet's drag
        // recogniser gives up.
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
        onPlatformViewCreated: (id) {
          _channel = MethodChannel('acquiro/menu-button/$id')
            ..setMethodCallHandler((call) async {
              // The only call is `select`, with the index sent as its id.
              final id = (call.arguments as Map)['id'] as String;
              final item = widget.items.elementAtOrNull(int.parse(id));
              if (mounted && item != null) widget.onSelected(item.value);
            });
        },
      ),
    );
  }
}
