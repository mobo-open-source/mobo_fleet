import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Active filters badge (CLAUDE.md §18).
///
/// A solid black pill (white text), visually matching the group-by pill it
/// usually sits beside.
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

    /// Same solid pill as the group-by pill beside it: black fill / white
    /// text (inverted in dark mode), count and label in one shade.
    final fg = isDark ? Colors.black : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? Colors.white : Colors.black,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$count Active',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg),
      ),
    );
  }
}
