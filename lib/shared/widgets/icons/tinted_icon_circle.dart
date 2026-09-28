import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Tinted icon circle (CLAUDE.md §16).
///
/// 46×46 circle filled with the semantic colour at 10% opacity, holding a
/// size-22 icon in that same colour. Fills stay flat — never a gradient.
class TintedIconCircle extends StatelessWidget {
  final IconData icon;

  /// Semantic colour from [StatusColors] (or the brand colour). Defaults to
  /// the brand colour.
  final Color color;
  final double size;
  final double iconSize;

  const TintedIconCircle({
    super.key,
    required this.icon,
    this.color = AppTheme.primaryColor,
    this.size = 46,
    this.iconSize = 22,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.1),
      ),
      child: Icon(icon, size: iconSize, color: color),
    );
  }
}

/// Solid action badge (CLAUDE.md §16) — e.g. the edit/camera overlay on an
/// avatar. 36×36 solid primary circle with a white 3px border.
class SolidActionBadge extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;

  const SolidActionBadge({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppTheme.primaryColor,
          border: Border.all(color: Colors.white, width: 3),
        ),
        child: Icon(icon, size: 18, color: Colors.white),
      ),
    );
  }
}
