import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Square checkbox (CLAUDE.md §7).
///
/// The style guide calls for a square checkbox — radius 4, primary fill when
/// checked, a 1.5–1.8px primary border when unchecked — rather than the
/// native round Material checkbox.
///
/// [value]     bool → checked/unchecked; pass null for indeterminate (shows
///             a dash instead of a checkmark).
/// [onChanged] null → disabled state (greyed out, non-interactive).
class MoboCheckbox extends StatefulWidget {
  final bool? value;
  final ValueChanged<bool>? onChanged;
  final double size;
  final double radius;

  /// Override the greyed-out disabled look with these colors instead — for
  /// a checkbox that is locked (onChanged: null) but must still read as
  /// "checked" rather than "disabled" (e.g. the currently active item in a
  /// selection list, which can't be unchecked but shouldn't look inert).
  final Color? disabledBorderColor;
  final Color? disabledFillColor;

  /// Border color to use while unchecked (and enabled) instead of the
  /// default primary color — for lists that use a neutral/muted border
  /// until checked rather than always showing the primary color.
  final Color? uncheckedBorderColor;
  final double borderWidth;

  const MoboCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = 22,
    this.radius = AppRadius.xs,
    this.disabledBorderColor,
    this.disabledFillColor,
    this.uncheckedBorderColor,
    this.borderWidth = 1.8,
  });

  @override
  State<MoboCheckbox> createState() => _MoboCheckboxState();
}

class _MoboCheckboxState extends State<MoboCheckbox>
    with SingleTickerProviderStateMixin {
  bool _hovering = false;
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 130),
      value: (widget.value == true) ? 1.0 : 0.0,
    );
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
  }

  @override
  void didUpdateWidget(MoboCheckbox old) {
    super.didUpdateWidget(old);
    if (widget.value == true) {
      _ctrl.forward();
    } else {
      _ctrl.reverse();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Color _borderColor(bool isDark) {
    if (widget.onChanged == null) {
      return widget.disabledBorderColor ??
          (isDark ? Colors.grey[700]! : Colors.grey[300]!);
    }
    if (widget.value != true && widget.uncheckedBorderColor != null) {
      return widget.uncheckedBorderColor!;
    }
    return AppTheme.primaryColor;
  }

  Color _fillColor(bool isDark) {
    if (widget.onChanged == null) {
      if (widget.value == false) return Colors.transparent;
      return widget.disabledFillColor ??
          (isDark ? Colors.grey[700]! : Colors.grey[300]!);
    }
    if (widget.value == true || widget.value == null) {
      return AppTheme.primaryColor;
    }
    if (_hovering) return AppTheme.primaryColor.withValues(alpha: 0.10);
    return Colors.transparent;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDisabled = widget.onChanged == null;

    return MouseRegion(
      cursor: isDisabled
          ? SystemMouseCursors.forbidden
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isDisabled
            ? null
            : () => widget.onChanged!(widget.value != true),
        child: AnimatedContainer(
          /// §21 — short, subtle state change.
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeInOut,
          width: widget.size,
          height: widget.size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(
              color: _borderColor(isDark),
              width: widget.borderWidth,
            ),
            color: _fillColor(isDark),
          ),
          child: widget.value == null
              ? Icon(
                  Icons.remove_rounded,
                  size: widget.size * 0.65,
                  color: Colors.white,
                )
              : (widget.value == true
                    ? ScaleTransition(
                        scale: _scale,
                        child: Icon(
                          Icons.check_rounded,
                          size: widget.size * 0.65,
                          color: Colors.white,
                        ),
                      )
                    : null),
        ),
      ),
    );
  }
}
