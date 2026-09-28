import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Settings-style section card, matching the Sales app's settings screen.
///
/// Flat-card shell (radius 12, [AppShadows.cardShadow], no border) with a
/// plain title — no icon rendered in the header, even though [icon] is
/// accepted, so a caller passing one behaves the same as Sales' own section
/// header (which likewise never surfaces the icon it is given).
class SectionCard extends StatelessWidget {
  final String title;
  final List<List<dynamic>> icon;
  final List<Widget> children;
  final Widget? headerTrailing;

  const SectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.headerTrailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                if (headerTrailing != null) headerTrailing!,
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}
