import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

class ActionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<List<dynamic>> icon;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool destructive;

  const ActionTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.onTap,
    this.trailing,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color titleColor = destructive
        ? const Color(0xFFD32F2F)
        : (isDark ? Colors.white : Colors.black87);
    final Color iconColor = destructive
        ? const Color(0xFFD32F2F)
        : (isDark ? Colors.grey[400]! : Colors.grey[600]!);

    /// A ListTile paints its background and ink on the nearest Material
    /// ancestor. These tiles sit inside decorated cards (SectionCard, the
    /// profile card), so without a Material of their own the card's own
    /// background would hide the splash.
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        leading: SizedBox(
          width: 36,
          height: 36,
          child: Center(
            child: HugeIcon(icon: icon, color: iconColor, size: 22),
          ),
        ),
        title: Text(
          title,
          style: TextStyle(
            color: titleColor,
            fontWeight: destructive ? FontWeight.w600 : FontWeight.normal,
            fontSize: 16,
          ),
        ),
        subtitle: subtitle.isNotEmpty
            ? Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              )
            : null,
        trailing:
            trailing ??
            Icon(
              Icons.chevron_right_rounded,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
    );
  }
}
