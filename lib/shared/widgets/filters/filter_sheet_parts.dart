import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';

/// Shared building blocks of the "Filter & Group By" sheets (vehicles,
/// drivers, activity), so all three read the same.

/// Light-mode fill of the option / active chips: brand @ 8% laid over white.
/// Opaque on purpose — a translucent fill glows on a dark sheet.
final Color _tintSolid = Color.alphaBlend(
  AppTheme.primaryColor.withValues(alpha: 0.08),
  Colors.white,
);

/// A selectable filter option: a rounded square (radius 8), no checkmark.
/// Picked, it is solid brand colour with white w600 text. At rest it is a
/// pale brand box with a grey outline in light mode and a neutral grey box in
/// dark mode.
class FilterOptionChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const FilterOptionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color fill;
    final Color outline;
    final Color text;
    if (selected) {
      fill = AppTheme.primaryColor;
      outline = AppTheme.primaryColor;
      text = Colors.white;
    } else if (isDark) {
      fill = Colors.grey[700]!;
      outline = Colors.grey[600]!;
      text = Colors.white;
    } else {
      fill = _tintSolid;
      outline = Colors.grey[300]!;
      text = Colors.black87;
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        // 1px less than the 8×12 inset, to make room for the outline.
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 11),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: outline),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: text,
            fontSize: 13,
            fontWeight: selected || isDark ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// One applied filter as a removable capsule with a trailing ×. Light: pale
/// brand box, brand @ 30% outline, brand text. Dark: deep brand box with the
/// brand text lightened to stay readable on it.
class ActiveFilterCapsule extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;

  const ActiveFilterCapsule({
    super.key,
    required this.label,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = isDark
        ? Color.alphaBlend(
            AppTheme.primaryColor.withValues(alpha: 0.3),
            const Color(0xFF1E1E1E),
          )
        : _tintSolid;
    final outline = isDark
        ? AppTheme.primaryColor.withValues(alpha: 0.6)
        : AppTheme.primaryColor.withValues(alpha: 0.3);
    final text = isDark
        ? HSLColor.fromColor(
            AppTheme.primaryColor,
          ).withLightness(0.62).toColor()
        : AppTheme.primaryColor;

    return GestureDetector(
      onTap: onRemove,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: text,
              ),
            ),
            const SizedBox(width: 6),
            HugeIcon(
              icon: HugeIcons.strokeRoundedMultiplicationSign,
              color: text,
              size: 14,
            ),
          ],
        ),
      ),
    );
  }
}

/// A group-by choice: a drawn radio, a title and a line saying what it does.
/// The whole row is the tap target, not just the 20px radio.
class GroupOptionTile extends StatelessWidget {
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  const GroupOptionTile({
    super.key,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              _RadioMark(selected: selected),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.secondaryLabelColor(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grey ring until picked; brand-coloured with a centre dot once picked.
class _RadioMark extends StatelessWidget {
  final bool selected;

  const _RadioMark({required this.selected});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeInOut,
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected
              ? AppTheme.primaryColor
              : AppTheme.secondaryLabelColor(isDark),
          width: selected ? 2 : 1.5,
        ),
      ),
      child: AnimatedScale(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        scale: selected ? 1 : 0,
        child: Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.primaryColor,
          ),
        ),
      ),
    );
  }
}
