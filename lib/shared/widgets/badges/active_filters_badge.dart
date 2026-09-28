import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Active filters badge (CLAUDE.md §18).
///
/// Outline-only with a transparent background — the one deliberate exception
/// among badges and chips, so it doesn't compete with the status badges and
/// tags it usually sits beside.
class ActiveFiltersBadge extends StatelessWidget {
  final int count;

  /// Hide entirely when there is nothing to report and a group-by pill is
  /// already showing on the same row (§18).
  final bool groupByPillVisible;

  const ActiveFiltersBadge({
    super.key,
    required this.count,
    this.groupByPillVisible = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (count == 0 && groupByPillVisible) return const SizedBox.shrink();

    if (count == 0) {
      return Text(
        'No filters applied',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: isDark
              ? Colors.white70
              : theme.colorScheme.onSurface.withValues(alpha: 0.7),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.2)
              : Colors.black.withValues(alpha: 0.1),
        ),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            'Active',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}
