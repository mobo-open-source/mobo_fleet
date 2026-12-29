import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// The chevron at the end of every select / date / search field, so they all
/// share one icon, size and grey instead of each field picking its own.
class DropdownArrow extends StatelessWidget {
  /// Shows the up arrow instead (a panel is open).
  final bool open;
  final bool isDark;

  const DropdownArrow({super.key, required this.isDark, this.open = false});

  @override
  Widget build(BuildContext context) {
    /// Centre with factors of 1 loosens the parent's constraints: a text
    /// field's suffix slot forces at least 48px, and a bare HugeIcon stretches
    /// to fill that instead of staying at [size].
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: HugeIcon(
        icon: open
            ? HugeIcons.strokeRoundedArrowUp01
            : HugeIcons.strokeRoundedArrowDown01,
        size: 18,
        color: isDark ? Colors.grey[300]! : Colors.grey[700]!,
      ),
    );
  }
}
