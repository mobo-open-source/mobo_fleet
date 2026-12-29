import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// The "grouped by …" pill shown next to the [ActiveFiltersBadge]. It is that
/// badge's twin — same fill (black, white in dark mode), padding, radius and
/// text size — with a layer icon in front, so the two read as one family.
class GroupByPill extends StatelessWidget {
  final String label;

  const GroupByPill({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.black : Colors.white;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? Colors.white : Colors.black,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HugeIcon(icon: HugeIcons.strokeRoundedLayer, size: 16, color: fg),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 90),
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
