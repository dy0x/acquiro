import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'native_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/transcription_provider.dart';
import '../theme/app_theme.dart';

class AppShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final path = GoRouterState.of(context).uri.path;
    // Hide nav bar when inside reader (/bible/book/abbr/chapter/verse = 5 segments)
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    final inReader = segments.length >= 5 && segments.first == 'bible';
    final (status, busy) = ref.watch(
      transcriptionProvider.select((state) => (state.status, state.busy)),
    );
    final showRecording = status.isActive && !path.startsWith('/listen');

    return Scaffold(
      extendBody: defaultTargetPlatform == TargetPlatform.iOS && !showRecording,
      body: navigationShell,
      bottomNavigationBar: inReader && !showRecording
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showRecording)
                  SafeArea(
                    bottom: inReader,
                    top: false,
                    child: Material(
                      color: colors.highlight,
                      shape: Border(top: BorderSide(color: colors.border)),
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.mic_rounded, color: colors.text),
                        title: Text(
                          status.label,
                          style: TextStyle(color: colors.text),
                        ),
                        subtitle: Text(
                          'Return to transcript',
                          style: TextStyle(color: colors.muted),
                        ),
                        onTap: () => context.go('/listen'),
                        trailing: IconButton(
                          tooltip: 'Stop and save transcript',
                          onPressed: busy
                              ? null
                              : ref.read(transcriptionProvider.notifier).stop,
                          icon: const Icon(Icons.stop_rounded),
                        ),
                      ),
                    ),
                  ),
                if (!inReader)
                  (defaultTargetPlatform == TargetPlatform.iOS
                      ? NativeTabBar.new
                      : _MinimalNavBar.new)(
                    currentIndex: navigationShell.currentIndex,
                    colors: colors,
                    onTap: (i) => navigationShell.goBranch(
                      i,
                      initialLocation: i == navigationShell.currentIndex,
                    ),
                  ),
              ],
            ),
    );
  }
}

class _MinimalNavBar extends StatelessWidget {
  final int currentIndex;
  final AppColors colors;
  final ValueChanged<int> onTap;

  const _MinimalNavBar({
    required this.currentIndex,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(top: BorderSide(color: colors.border, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              _NavItem(
                icon: Icons.book_outlined,
                activeIcon: Icons.book_rounded,
                label: 'Bible',
                active: currentIndex == 0,
                colors: colors,
                onTap: () => onTap(0),
              ),
              _NavItem(
                icon: Icons.search_outlined,
                activeIcon: Icons.search_rounded,
                label: 'Search',
                active: currentIndex == 1,
                colors: colors,
                onTap: () => onTap(1),
              ),
              _NavItem(
                icon: Icons.hearing_outlined,
                activeIcon: Icons.hearing_rounded,
                label: 'Listen',
                active: currentIndex == 2,
                colors: colors,
                onTap: () => onTap(2),
              ),
              _NavItem(
                icon: Icons.more_horiz_rounded,
                activeIcon: Icons.more_horiz_rounded,
                label: 'More',
                active: currentIndex == 3,
                colors: colors,
                onTap: () => onTap(3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final AppColors colors;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? colors.text : colors.verseNumber;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(active ? activeIcon : icon, size: 22, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: color,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
