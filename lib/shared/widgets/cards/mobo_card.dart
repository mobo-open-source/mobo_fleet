import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// The canonical "flat card".
///
/// The single most-reused pattern: `InkWell` + `Container` rather than a stock
/// `ListTile`, so the caller keeps full control of title/subtitle/badge/
/// trailing layout. Separation between cards comes from the 12px bottom margin
/// — never a `Divider`.
class MoboCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Defaults to the card margin: 12px below.
  final EdgeInsetsGeometry? margin;

  /// Defaults to the card padding: 14 all round.
  final EdgeInsetsGeometry padding;

  /// Use the kanban variant: a 1px border and no shadow, so cards don't
  /// visually compete inside a column.
  final bool borderOnly;

  /// Swap the standard card shadow for the softer, more diffused
  /// [AppShadows.soft] — used by the vehicle and driver lists.
  final bool softShadow;

  const MoboCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.margin,
    this.padding = const EdgeInsets.all(14),
    this.borderOnly = false,
    this.softShadow = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        margin: margin ?? const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppTheme.surface(isDark),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: borderOnly
                ? (isDark ? Colors.grey[700]! : Colors.grey[200]!)
                : AppTheme.cardBorder(isDark),
            width: borderOnly ? 1 : 0.5,
          ),
          boxShadow: borderOnly
              ? null
              : (softShadow ? AppShadows.soft(isDark) : AppShadows.card),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Larger section/panel container — radius 16 with
/// [AppShadows.panelShadow] instead of the list-item recipe.
class MoboPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry padding;

  const MoboPanel({
    super.key,
    required this.child,
    this.margin,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: AppTheme.surface(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppTheme.cardBorder(isDark), width: 0.5),
        boxShadow: AppShadows.panel(isDark),
      ),
      child: child,
    );
  }
}
