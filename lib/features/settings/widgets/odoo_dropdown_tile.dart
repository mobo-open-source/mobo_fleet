import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:shimmer/shimmer.dart';

class OdooDropdownTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<List<dynamic>> icon;
  final String? selectedValue;
  final List<Map<String, dynamic>> options;
  final bool isLoading;
  final Function(String?) onChanged;
  final String displayKey;
  final String valueKey;
  final DateTime? lastUpdated;

  const OdooDropdownTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selectedValue,
    required this.options,
    required this.isLoading,
    required this.onChanged,
    required this.displayKey,
    required this.valueKey,
    this.lastUpdated,
  });

  Widget _buildShimmerBox(
    BuildContext context, {
    required double width,
    required double height,
    double borderRadius = 8,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? Colors.grey.shade800 : Colors.grey.shade300;

    return Shimmer.fromColors(
      baseColor: baseColor,
      highlightColor: isDark ? Colors.grey.shade600 : Colors.grey.shade100,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: isDark ? Colors.grey.shade700 : Colors.white,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }

  String _formatLastUpdated(DateTime? dt) {
    if (dt == null) return '';
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    /// Ensure the currently selected value exists in the options list
    final bool hasCurrent = options.any(
      (option) => option[valueKey] == selectedValue,
    );
    final List<Map<String, dynamic>> effectiveOptions = hasCurrent
        ? options
        : [
            {valueKey: selectedValue, displayKey: selectedValue},
            ...options,
          ];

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
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : Colors.black87,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
            if (lastUpdated != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Last updated • ${_formatLastUpdated(lastUpdated)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey[500] : Colors.grey[500],
                  ),
                ),
              ),
          ],
        ),
        trailing: (isLoading && options.isEmpty)
            ? _buildShimmerBox(
                context,

                /// Match the real dropdown's own width (below) so the
                /// loading and loaded states don't visibly jump in size.
                width: MediaQuery.of(context).size.width * .35,
                height: 32,
              )
            : SizedBox(
                width: MediaQuery.of(context).size.width * .35,
                child: DropdownButton<String>(
                  isExpanded: true,
                  value:
                      effectiveOptions.any(
                        (option) => option[valueKey] == selectedValue,
                      )
                      ? selectedValue
                      : null,
                  onChanged: onChanged,
                  underline: const SizedBox(),
                  selectedItemBuilder: (context) {
                    return effectiveOptions.map((option) {
                      final String displayText =
                          (option[displayKey] ?? option[valueKey] ?? '')
                              .toString();
                      return Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          displayText,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      );
                    }).toList();
                  },
                  items: effectiveOptions.map((Map<String, dynamic> option) {
                    final String displayText =
                        (option[displayKey] ?? option[valueKey] ?? '')
                            .toString();

                    return DropdownMenuItem<String>(
                      value: option[valueKey],
                      child: Text(
                        displayText,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
    );
  }
}
