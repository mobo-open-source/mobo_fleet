import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Collapsible grouped-section header (CLAUDE.md §12).
///
/// Use sparingly — only above a *grouped* list/kanban section. The plain
/// group-by dropdown (§7) covers most cases. A 12px `InkWell` ripple sits
/// inside a 16px shell, per the recipe.
class GroupByHeader extends StatelessWidget {
  final String groupName;
  final int itemCount;
  final bool isExpanded;
  final VoidCallback onToggle;

  /// Optional summary badge (e.g. a total) shown before the chevron.
  final Widget? summaryBadge;

  const GroupByHeader({
    super.key,
    required this.groupName,
    required this.itemCount,
    required this.isExpanded,
    required this.onToggle,
    this.summaryBadge,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            blurRadius: 16,
            spreadRadius: 2,
            offset: const Offset(0, 6),
            color: Colors.black.withValues(alpha: 0.08),
          ),
        ],
      ),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      groupName,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$itemCount items',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppTheme.secondaryLabelColor(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              if (summaryBadge != null) ...[
                summaryBadge!,
                const SizedBox(width: 8),
              ],
              Icon(
                isExpanded
                    ? Icons.keyboard_arrow_up
                    : Icons.keyboard_arrow_down,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
