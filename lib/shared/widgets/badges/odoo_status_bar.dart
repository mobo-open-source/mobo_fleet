import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Horizontal, chevron-connected status/stage bar — the mobile equivalent of
/// Odoo's own statusbar widget on a form (e.g. New > Running > Expired >
/// Cancelled). [options] should be the `[value, label]` pairs straight from
/// the model's own selection field (see `fields_get`), so segment labels
/// always match whatever this Odoo instance actually defines. Tapping a
/// non-current segment calls [onSelect] with its raw value.
class OdooStatusBar extends StatelessWidget {
  final List<List<dynamic>> options;
  final String? currentValue;
  final bool isDarkTheme;
  final bool isUpdating;
  final ValueChanged<String> onSelect;

  const OdooStatusBar({
    super.key,
    required this.options,
    required this.currentValue,
    required this.isDarkTheme,
    required this.onSelect,
    this.isUpdating = false,
  });

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.surface(isDarkTheme),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppTheme.cardBorder(isDarkTheme), width: 0.5),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: [
          for (int i = 0; i < options.length; i++) ...[
            if (i > 0)
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: isDarkTheme ? Colors.grey[700] : Colors.grey[300],
              ),
            Expanded(
              child: _StatusBarSegment(
                value: options[i][0].toString(),
                label: options[i][1].toString(),
                isCurrent: options[i][0].toString() == currentValue,
                isDarkTheme: isDarkTheme,
                onTap: isUpdating
                    ? null
                    : () {
                        final value = options[i][0].toString();
                        if (value == currentValue) return;
                        onSelect(value);
                      },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBarSegment extends StatelessWidget {
  final String value;
  final String label;
  final bool isCurrent;
  final bool isDarkTheme;
  final VoidCallback? onTap;

  const _StatusBarSegment({
    required this.value,
    required this.label,
    required this.isCurrent,
    required this.isDarkTheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color color = StatusColors.colorFor(value);

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isCurrent
              ? color.withValues(alpha: isDarkTheme ? 0.2 : 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: isCurrent ? Border.all(color: color, width: 1.2) : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
            color: isCurrent
                ? color
                : (isDarkTheme ? Colors.grey[400] : Colors.grey[600]),
          ),
        ),
      ),
    );
  }
}
