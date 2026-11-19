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
  final Widget? _fill;

  const SkinPage({
    super.key,
    required this.title,
    this.actions = const [],
    required this.children,
  }) : _fill = null;

  /// A page whose [body] fills the space under the bar and scrolls on its
  /// own, such as a column with an expanding transcript. The page itself does
  /// not scroll, so the large title stays expanded.
  const SkinPage.fill({
    super.key,
    required this.title,
    this.actions = const [],
    required Widget body,
  }) : children = const [],
       _fill = body;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (_isIOS) {
      return Scaffold(
        backgroundColor: colors.background,
        body: CustomScrollView(
          physics: _fill == null ? null : const NeverScrollableScrollPhysics(),
          slivers: [
            CupertinoSliverNavigationBar(
              backgroundColor: colors.background.withAlpha(0xFF),
              border: Border(
                bottom: BorderSide(color: colors.border, width: 0.5),
              ),
              largeTitle: Text(title, style: TextStyle(color: colors.text)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
            if (_fill case final fill?)
              SliverFillRemaining(hasScrollBody: true, child: fill)
            else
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
      body: _fill ?? ListView(children: children),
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
/// by hairline separators. Drawn the same on every platform. Set [onSheet]
/// inside a bottom sheet: sheets are painted `surface`, which is also the card
/// fill on a page, so the card steps to the divider tone to stay visible.
class SkinGroup extends StatelessWidget {
  final String label;
  final List<Widget> children;
  final bool onSheet;

  /// Where the hairlines start; 50 clears a [SkinTile] icon, a row without one
  /// uses its own left padding.
  final double dividerIndent;

  const SkinGroup({
    super.key,
    required this.label,
    required this.children,
    this.onSheet = false,
    this.dividerIndent = 50,
  });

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
            color: onSheet ? colors.divider : colors.groupedFill,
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
                      indent: dividerIndent,
                      color: onSheet
                          ? colors.muted.withAlpha(77)
                          : colors.border,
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
    // One node, so a screen reader reads the label with its switch.
    return MergeSemantics(
      child: InkWell(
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

  /// Overrides the label colour of a [SkinButtonStyle.plain] button, for back
  /// buttons that read as ink rather than accent.
  final Color? foreground;

  const SkinButton({
    super.key,
    this.style = SkinButtonStyle.filled,
    required this.onPressed,
    required this.child,
    this.icon,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return _isIOS ? _cupertino(context) : _material();
  }

  Widget _cupertino(BuildContext context) {
    final colors = AppColors.of(context);
    final (fill, labelColor) = switch (style) {
      SkinButtonStyle.filled => (colors.accent, colors.background),
      SkinButtonStyle.tinted => (colors.accentWash, colors.accent),
      SkinButtonStyle.plain => (null, foreground ?? colors.accent),
    };
    return CupertinoButton(
      onPressed: onPressed,
      color: fill,
      foregroundColor: labelColor,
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
    final textStyle = foreground == null
        ? null
        : TextButton.styleFrom(foregroundColor: foreground);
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
            ? TextButton(onPressed: onPressed, style: textStyle, child: child)
            : TextButton.icon(
                onPressed: onPressed,
                style: textStyle,
                icon: icon,
                label: child,
              ),
    };
  }
}

/// An icon-only button with a 44 pt target. On iOS it is a [CupertinoButton]
/// with system press feedback; elsewhere an [IconButton]. A null [onPressed]
/// disables it. [color] defaults to the reading theme's text colour on iOS and
/// to the Material default elsewhere.
class SkinIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;

  const SkinIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.size = 22,
  });

  @override
  Widget build(BuildContext context) {
    if (!_isIOS) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: size, color: color),
      );
    }
    return Tooltip(
      message: tooltip,
      child: CupertinoButton(
        minimumSize: const Size(44, 44),
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        child: Icon(
          icon,
          size: size,
          color: color ?? AppColors.of(context).text,
        ),
      ),
    );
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
