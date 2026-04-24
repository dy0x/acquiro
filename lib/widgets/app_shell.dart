import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';

class AppShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final path = GoRouterState.of(context).uri.path;
    // Hide nav bar when inside reader (/bible/book/abbr/chapter/verse = 5 segments)
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    final inReader = segments.length >= 5 && segments.first == 'bible';

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: inReader
          ? null
          : _MinimalNavBar(
              currentIndex: navigationShell.currentIndex,
              colors: colors,
              onTap: (i) => navigationShell.goBranch(
                i,
                initialLocation: i == navigationShell.currentIndex,
              ),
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
              _NavItem(icon: Icons.book_outlined, activeIcon: Icons.book_rounded,
                  label: 'Bible', active: currentIndex == 0, colors: colors, onTap: () => onTap(0)),
              _NavItem(icon: Icons.search_outlined, activeIcon: Icons.search_rounded,
                  label: 'Search', active: currentIndex == 1, colors: colors, onTap: () => onTap(1)),
              _NavItem(icon: Icons.more_horiz_rounded, activeIcon: Icons.more_horiz_rounded,
                  label: 'More', active: currentIndex == 2, colors: colors, onTap: () => onTap(2)),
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
            Text(label, style: TextStyle(fontSize: 10, color: color,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400)),
          ],
        ),
      ),
    );
  }
}
