import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Generic single-select dropdown styled per CLAUDE.md §7.
///
/// The typed sibling of [CustomDropdownField] — same filled container, radius
/// and focus ring, but parameterised on the value type.
class CustomDropdown<T> extends StatelessWidget {
  final T? value;
  final String labelText;
  final String? hintText;
  final ValueChanged<T?>? onChanged;
  final String? Function(T?)? validator;
  final bool isDark;
  final List<DropdownMenuItem<T>> items;
  final bool enabled;

  /// Draws a visible grey resting border instead of a transparent one.
  final bool showBorder;

  /// §2 — renders the label bold.
  final bool emphasizeLabel;

  /// Appends the red bold `" *"` required marker to the label (§6).
  final bool isRequired;

  const CustomDropdown({
    super.key,
    required this.value,
    required this.labelText,
    required this.onChanged,
    required this.items,
    this.hintText,
    this.validator,
    this.isDark = false,
    this.enabled = true,
    this.showBorder = false,
    this.emphasizeLabel = false,
    this.isRequired = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color restingBorder = showBorder
        ? (isDark ? Colors.grey[700]! : Colors.grey[300]!)
        : Colors.transparent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: labelText,
            style: TextStyle(
              fontSize: 16,
              fontWeight: emphasizeLabel ? FontWeight.bold : FontWeight.normal,
              color: AppTheme.labelColor(isDark),
            ),
            children: isRequired
                ? const <InlineSpan>[
                    TextSpan(
                      text: ' *',
                      style: TextStyle(
                        color: StatusColors.red,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ]
                : null,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<T>(
          initialValue: value,
          isExpanded: true,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: enabled ? AppTheme.primaryColor : Colors.grey,
          ),
          hint: hintText != null
              ? Text(
                  hintText!,
                  style: TextStyle(
                    fontWeight: FontWeight.w400,
                    fontStyle: FontStyle.italic,
                    color: AppTheme.hintColor(isDark),
                  ),
                  overflow: TextOverflow.ellipsis,
                )
              : null,
          decoration: InputDecoration(
            filled: true,
            fillColor: enabled
                ? AppTheme.inputFill(isDark)
                : (isDark ? Colors.grey[900] : Colors.grey[100]),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide(color: restingBorder, width: 1),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide(color: restingBorder, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: const BorderSide(
                color: AppTheme.primaryColor,
                width: 1.5,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: const BorderSide(color: StatusColors.red, width: 1),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: const BorderSide(color: StatusColors.red, width: 2),
            ),
            errorStyle: const TextStyle(
              color: StatusColors.red,
              fontSize: 12,
            ),
          ),

          /// §7 — selected item text is w600/16.
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black87,
          ),
          dropdownColor: isDark ? AppTheme.darkPopupSurface : Colors.white,
          items: items,
          onChanged: enabled ? onChanged : null,
          validator: validator,
        ),
      ],
    );
  }
}
