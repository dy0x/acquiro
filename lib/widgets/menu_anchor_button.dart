import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/glass_presenter.dart';
import '../theme/app_theme.dart';
import 'popup_route_observer.dart';

/// Slice 4 proof of concept (disposable). A capsule button that opens a
/// UIKit menu (approach A: the menu belongs to a platform-view UIButton).
/// Elsewhere it falls back to Flutter's menu.
class MenuAnchorButton extends StatefulWidget {
  final String label;
  final List<PresenterMenuItem> items;
  final ValueChanged<String> onSelected;
  final AppColors colors;

  /// Native views normally leave the tree while a popup is open
  /// ([popupRouteDepth]). The proof screen turns this off on purpose to see
  /// whether the button renders and responds inside a Flutter sheet.
  final bool hideUnderPopups;

  /// Native lifecycle and menu events, for the proof screen's log.
  final ValueChanged<String>? onEvent;

  const MenuAnchorButton({
    super.key,
    required this.label,
    required this.items,
    required this.onSelected,
    required this.colors,
    this.hideUnderPopups = true,
    this.onEvent,
  });

  @override
  State<MenuAnchorButton> createState() => _MenuAnchorButtonState();
}

class _MenuAnchorButtonState extends State<MenuAnchorButton> {
  MethodChannel? _channel;

  String get _selectedTitle => widget.items
      .firstWhere((i) => i.selected, orElse: () => widget.items.first)
      .title;

  bool get _hidden => widget.hideUnderPopups && popupRouteDepth.value > 0;

  Map<String, Object> get _configuration => {
    'hidden': _hidden,
    'label': widget.label,
    'selectedTitle': _selectedTitle,
    'items': [for (final i in widget.items) i.toMap()],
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
  void didUpdateWidget(MenuAnchorButton oldWidget) {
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
    final height =
        MediaQuery.textScalerOf(
          context,
        ).scale(17).clamp(22.0, double.infinity) +
        24;
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return _fallback(height);
    }
    if (_hidden) {
      _channel = null;
      return SizedBox(height: height);
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: UiKitView(
        viewType: 'acquiro/menu-button',
        creationParams: _configuration,
        creationParamsCodec: const StandardMessageCodec(),
        // The UIButton gets touches at once, instead of after the sheet's
        // drag recogniser gives up.
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
        onPlatformViewCreated: (id) {
          widget.onEvent?.call('platform view $id created');
          _channel = MethodChannel('acquiro/menu-button/$id');
          _channel!.setMethodCallHandler((call) async {
            if (!mounted) return;
            final args = call.arguments as Map<Object?, Object?>?;
            switch (call.method) {
              case 'select':
                widget.onSelected(args?['id'] as String);
              case 'event':
                final size = args?['width'] == null
                    ? ''
                    : ' (${args!['width']} x ${args['height']} pt)';
                widget.onEvent?.call('native ${args?['type']}$size');
            }
          });
        },
      ),
    );
  }

  Widget _fallback(double height) {
    return Builder(
      builder: (context) => SizedBox(
        height: height,
        width: double.infinity,
        child: CupertinoButton(
          onPressed: () async {
            final box = context.findRenderObject() as RenderBox;
            final rect = box.localToGlobal(Offset.zero) & box.size;
            final result = await const GlassPresenter().showMenuAtAnchor(
              context,
              MenuRequest(
                anchor: rect,
                items: widget.items,
                dark: Theme.of(context).brightness == Brightness.dark,
                tint: widget.colors.accent.toARGB32(),
              ),
            );
            if (result is PresenterChosen) widget.onSelected(result.id);
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  _selectedTitle,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: widget.colors.accent),
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                CupertinoIcons.chevron_up_chevron_down,
                size: 16,
                color: widget.colors.accent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
