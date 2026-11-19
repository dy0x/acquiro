import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'popup_route_observer.dart';

/// A floating round control. On iOS it is a UIKit button so it picks up
/// Liquid Glass (iOS 26) or a system material (earlier versions); elsewhere
/// it falls back to a flat Flutter button.
class GlassIconButton extends StatefulWidget {
  final IconData icon;
  final String symbol;
  final String label;
  final VoidCallback? onPressed;
  final AppColors colors;
  final double size;

  const GlassIconButton({
    super.key,
    required this.icon,
    required this.symbol,
    required this.label,
    required this.onPressed,
    required this.colors,
    this.size = 48,
  });

  @override
  State<GlassIconButton> createState() => _GlassIconButtonState();
}

class _GlassIconButtonState extends State<GlassIconButton> {
  MethodChannel? _channel;

  Map<String, Object> get _configuration => {
    'hidden': popupRouteDepth.value > 0,
    'symbol': widget.symbol,
    'label': widget.label,
    'enabled': widget.onPressed != null,
    'dark': Theme.of(context).brightness == Brightness.dark,
    'tint': widget.colors.accent.toARGB32(),
  };

  @override
  void initState() {
    super.initState();
    popupRouteDepth.addListener(_popupsChanged);
  }

  void _popupsChanged() {
    _channel?.invokeMethod<void>('update', _configuration);
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(GlassIconButton oldWidget) {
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
    popupRouteDepth.removeListener(_popupsChanged);
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) return _fallback();
    // A popup's backdrop blur cannot sample across a native view, even a
    // hidden one, so the button leaves the tree while a popup is open.
    if (popupRouteDepth.value > 0) {
      _channel = null;
      return SizedBox.square(dimension: widget.size);
    }
    return Semantics(
      button: true,
      enabled: widget.onPressed != null,
      label: widget.label,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: widget.size,
        child: UiKitView(
          viewType: 'acquiro/glass-button',
          creationParams: _configuration,
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: (id) {
            _channel = MethodChannel('acquiro/glass-button/$id');
            _channel!.setMethodCallHandler((call) async {
              if (call.method == 'tap' && mounted) widget.onPressed?.call();
            });
          },
        ),
      ),
    );
  }

  Widget _fallback() {
    final colors = widget.colors;
    return DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 2),
            blurRadius: 10,
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        shape: CircleBorder(side: BorderSide(color: colors.border, width: 0.5)),
        child: IconButton(
          tooltip: widget.label,
          onPressed: widget.onPressed,
          iconSize: 22,
          constraints: BoxConstraints.tightFor(
            width: widget.size,
            height: widget.size,
          ),
          color: colors.text,
          disabledColor: colors.verseNumber,
          icon: Icon(widget.icon),
        ),
      ),
    );
  }
}
