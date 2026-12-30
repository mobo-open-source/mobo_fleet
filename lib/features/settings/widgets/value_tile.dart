import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:shimmer/shimmer.dart';

/// A setting that is only shown here: its value is decided in Odoo.
class ValueTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<List<dynamic>> icon;

  /// Null while unknown: a placeholder while [isLoading], a dash otherwise.
  final String? value;
  final bool isLoading;

  const ValueTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.value,
    required this.isLoading,
  });

  Widget _buildShimmerBox(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Shimmer.fromColors(
      baseColor: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
      highlightColor: isDark ? Colors.grey.shade600 : Colors.grey.shade100,
      child: Container(
        width: 70,
        height: 16,
        decoration: BoxDecoration(
          color: isDark ? Colors.grey.shade700 : Colors.white,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    /// Wrapped in its own Material so the ListTile paints its ink on a
    /// surface above the enclosing card's decorated background.
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        leading: HugeIcon(
          icon: icon,
          color: isDark ? Colors.grey[400] : Colors.black,
          size: 22,
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.grey[400] : Colors.grey[600],
          ),
        ),
        trailing: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 130),
          child: (isLoading && value == null)
              ? _buildShimmerBox(context)
              : Text(
                  value ?? '-',
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                  style: TextStyle(
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
    );
  }
}
