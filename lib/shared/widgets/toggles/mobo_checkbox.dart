import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Square checkbox (CLAUDE.md §7).
///
/// The style guide calls for a square checkbox — radius 4, primary fill when
/// checked, a 1.5px primary border when unchecked — rather than the native
/// round Material checkbox.
class MoboCheckbox extends StatefulWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final double size;
  final double radius;

  /// Override the greyed-out disabled look with these colors instead — for
  /// a checkbox that is locked (onChanged: null) but must still read as
  /// "checked" rather than "disabled" (e.g. the currently active item in a
  /// selection list, which can't be unchecked but shouldn't look inert).
  final Color? disabledBorderColor;
  final Color? disabledFillColor;

  const MoboCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = 22,
    this.radius = AppRadius.xs,
    this.disabledBorderColor,
    this.disabledFillColor,
  });

  @override
  State<MoboCheckbox> createState() => _MoboCheckboxState();
}

class _MoboCheckboxState extends State<MoboCheckbox> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDisabled = widget.onChanged == null;

    final Color borderColor = isDisabled
        ? (widget.value
              ? (widget.disabledBorderColor ??
                    (isDark ? Colors.grey[700]! : Colors.grey[300]!))
              : (isDark ? Colors.grey[700]! : Colors.grey[300]!))
        : AppTheme.primaryColor;

    final Color fillColor;
    if (widget.value) {
      fillColor = isDisabled
          ? (widget.disabledFillColor ??
                (isDark ? Colors.grey[700]! : Colors.grey[300]!))
          : AppTheme.primaryColor;
    } else if (_hovering && !isDisabled) {
      fillColor = AppTheme.primaryColor.withValues(alpha: 0.10);
    } else {
      fillColor = Colors.transparent;
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: isDisabled ? null : () => widget.onChanged!(!widget.value),
        child: AnimatedContainer(
          /// §21 — short, subtle state change.
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          width: widget.size,
          height: widget.size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(color: borderColor, width: 1.5),
            color: fillColor,
          ),
          child: widget.value
              ? Icon(
                  Icons.check_rounded,
                  size: widget.size * 0.64,
                  color: (isDisabled && widget.disabledFillColor == null)
                      ? (isDark ? Colors.grey[400] : Colors.grey[500])
                      : Colors.white,
                )
              : null,
        ),
      ),
    );
  }
}
