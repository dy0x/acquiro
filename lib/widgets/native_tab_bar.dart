import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

class NativeTabBar extends StatefulWidget {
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
  State<NativeTabBar> createState() => _NativeTabBarState();
}

class _NativeTabBarState extends State<NativeTabBar> {
  MethodChannel? _channel;

  Map<String, Object> get _configuration => {
    'selectedIndex': widget.currentIndex,
    'dark': Theme.of(context).brightness == Brightness.dark,
    'tint': widget.colors.text.toARGB32(),
    'muted': widget.colors.verseNumber.toARGB32(),
  };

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
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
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
    );
  }
}
