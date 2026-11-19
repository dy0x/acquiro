import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/definition_panel_controller.dart';

import '../theme/app_theme.dart';
import 'popup_route_observer.dart';

class NativeTabBar extends ConsumerStatefulWidget {
  final int currentIndex;
  final AppColors colors;
  final ValueChanged<int> onTap;

  const NativeTabBar({
    super.key,
    required this.currentIndex,
    required this.colors,
    required this.onTap,
  });

  @override
  ConsumerState<NativeTabBar> createState() => _NativeTabBarState();
}

class _NativeTabBarState extends ConsumerState<NativeTabBar> {
  MethodChannel? _channel;

  Map<String, Object> get _configuration => {
    'hidden':
        ref.read(definitionPanelControllerProvider).isPanelOpen ||
        popupRouteDepth.value > 0,
    'selectedIndex': widget.currentIndex,
    'dark': Theme.of(context).brightness == Brightness.dark,
    'tint': widget.colors.accent.toARGB32(),
    'muted': widget.colors.verseNumber.toARGB32(),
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
  void didUpdateWidget(NativeTabBar oldWidget) {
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
    ref.listen(
      definitionPanelControllerProvider.select((state) => state.isPanelOpen),
      (_, _) => _channel?.invokeMethod<void>('update', _configuration),
    );
    final hidden =
        ref.watch(
          definitionPanelControllerProvider.select(
            (state) => state.isPanelOpen,
          ),
        ) ||
        popupRouteDepth.value > 0;
    return ExcludeSemantics(
      excluding: hidden,
      child: IgnorePointer(
        ignoring: hidden,
        child: SizedBox(
          height: 62 + MediaQuery.paddingOf(context).bottom,
          child: UiKitView(
            viewType: 'acquiro/native-tab-bar',
            creationParams: _configuration,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: (id) {
              _channel = MethodChannel('acquiro/native-tab-bar/$id');
              _channel!.setMethodCallHandler((call) async {
                if (call.method == 'select' && mounted) {
                  widget.onTap(call.arguments as int);
                }
              });
              _channel!.invokeMethod<void>('update', _configuration);
            },
          ),
        ),
      ),
    );
  }
}
