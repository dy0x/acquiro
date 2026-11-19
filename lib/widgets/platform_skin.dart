import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;

/// A scrolling page with a collapsing large title on iOS.
class SkinPage extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  final List<Widget> children;

  const SkinPage({
    super.key,
    required this.title,
    this.actions = const [],
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (_isIOS) {
      return Scaffold(
        backgroundColor: colors.background,
        body: CustomScrollView(
          slivers: [
            CupertinoSliverNavigationBar(
              backgroundColor: colors.background.withAlpha(0xFF),
              border: Border(
                bottom: BorderSide(color: colors.border, width: 0.5),
              ),
              largeTitle: Text(title, style: TextStyle(color: colors.text)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
            SliverList.list(children: children),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(title),
        actions: actions,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(0.5),
          child: Divider(height: 0.5, thickness: 0.5, color: colors.border),
        ),
      ),
      body: ListView(children: children),
    );
  }
}

/// The small caps label above a [SkinGroup]. Drawn the same on every platform.
class SkinSectionLabel extends StatelessWidget {
  final String label;

  const SkinSectionLabel(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 7),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.2,
          color: AppColors.of(context).muted,
        ),
      ),
    );
  }
}

/// An inset grouped list section: a label over a rounded card of rows split
/// by hairline separators. Drawn the same on every platform.
class SkinGroup extends StatelessWidget {
  final String label;
  final List<Widget> children;

  const SkinGroup({super.key, required this.label, required this.children});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SkinSectionLabel(label),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            color: colors.groupedFill,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                for (final (index, child) in children.indexed) ...[
                  if (index > 0)
                    Divider(
                      height: 0.5,
                      thickness: 0.5,
                      indent: 50,
                      color: colors.border,
                    ),
                  child,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A row inside a [SkinGroup]: icon, label, optional subtitle and an optional
/// [trailing] widget such as a switch. Without [trailing], a tappable row
/// shows a chevron. Drawn the same on every platform.
class SkinTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double minHeight;

  const SkinTile({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.minHeight = 48,
  }) : assert(minHeight >= 44);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final trailing =
        this.trailing ??
        (onTap == null
            ? null
            : Icon(
                CupertinoIcons.chevron_right,
                size: 18,
                color: colors.verseNumber,
              ));
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            children: [
              Icon(icon, size: 20, color: colors.muted),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(fontSize: 16, color: colors.text),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: TextStyle(fontSize: 12, color: colors.muted),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

enum SkinButtonStyle { filled, tinted, plain }

/// A text button. On iOS it is a capsule [CupertinoButton] with system press
/// feedback; elsewhere it is a Material [FilledButton], tonal [FilledButton]
/// or [TextButton]. A null [onPressed] disables it.
class SkinButton extends StatelessWidget {
  final SkinButtonStyle style;
  final VoidCallback? onPressed;
  final Widget child;
  final IconData? icon;

  const SkinButton({
    super.key,
    this.style = SkinButtonStyle.filled,
    required this.onPressed,
    required this.child,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return _isIOS ? _cupertino(context) : _material();
  }

  Widget _cupertino(BuildContext context) {
    final colors = AppColors.of(context);
    final (fill, foreground) = switch (style) {
      SkinButtonStyle.filled => (colors.accent, colors.background),
      SkinButtonStyle.tinted => (colors.accentWash, colors.accent),
      SkinButtonStyle.plain => (null, colors.accent),
    };
    return CupertinoButton(
      onPressed: onPressed,
      color: fill,
      foregroundColor: foreground,
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      // CupertinoButton only takes a radius; one this large draws a capsule.
      borderRadius: BorderRadius.circular(999),
      child: icon == null
          ? child
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [Icon(icon, size: 18), const SizedBox(width: 6), child],
            ),
    );
  }

  Widget _material() {
    final icon = this.icon == null ? null : Icon(this.icon, size: 18);
    return switch (style) {
      SkinButtonStyle.filled =>
        icon == null
            ? FilledButton(onPressed: onPressed, child: child)
            : FilledButton.icon(onPressed: onPressed, icon: icon, label: child),
      SkinButtonStyle.tinted =>
        icon == null
            ? FilledButton.tonal(onPressed: onPressed, child: child)
            : FilledButton.tonalIcon(
                onPressed: onPressed,
                icon: icon,
                label: child,
              ),
      SkinButtonStyle.plain =>
        icon == null
            ? TextButton(onPressed: onPressed, child: child)
            : TextButton.icon(onPressed: onPressed, icon: icon, label: child),
    };
  }
}

/// A busy indicator: [CupertinoActivityIndicator] on iOS,
/// [CircularProgressIndicator] elsewhere. [size] is the overall diameter.
class SkinSpinner extends StatelessWidget {
  final double size;

  const SkinSpinner({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    if (_isIOS) return CupertinoActivityIndicator(radius: size / 2);
    return SizedBox.square(
      dimension: size,
      child: const CircularProgressIndicator(strokeWidth: 2),
    );
  }
}
