import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Quantity / numeric field (CLAUDE.md §6).
///
/// A plain numeric field with a label above it — deliberately not a +/− stepper.
/// Use it for any quantity-entry field (odometer value, fuel litres, service
/// cost, adjustment quantity). Falls back to `"0.0"` when left empty rather
/// than staying blank.
class MoboQuantityField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hintText;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  /// Value written into the field when it is left empty on blur.
  final String emptyFallback;

  /// Allow a decimal point. Set false for whole-number entry.
  final bool allowDecimal;
  final bool enabled;
  final Widget? suffixIcon;

  const MoboQuantityField({
    super.key,
    required this.controller,
    this.label = 'Quantity',
    this.hintText,
    this.validator,
    this.onChanged,
    this.emptyFallback = '0.0',
    this.allowDecimal = true,
    this.enabled = true,
    this.suffixIcon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppTheme.subtitleColor(isDark),
            fontSize: 16,
            fontWeight: FontWeight.normal,
          ),
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: controller,
          enabled: enabled,
          onChanged: onChanged,
          validator: validator,
          keyboardType: TextInputType.numberWithOptions(decimal: allowDecimal),
          cursorColor: AppTheme.primaryColor,
          onTapOutside: (_) {
            /// §6 — default to the fallback instead of leaving it blank.
            if (controller.text.trim().isEmpty) {
              controller.text = emptyFallback;
              onChanged?.call(controller.text);
            }
            FocusManager.instance.primaryFocus?.unfocus();
          },
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black,
          ),
          decoration: InputDecoration(
            hintText: hintText ?? label,
            suffixIcon: suffixIcon,
            hintStyle: TextStyle(
              fontWeight: FontWeight.w400,
              fontStyle: FontStyle.italic,
              color: AppTheme.hintColor(isDark),
            ),
            filled: true,
            fillColor: AppTheme.inputFill(isDark),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.circular(AppRadius.numeric),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: const BorderSide(
                color: AppTheme.primaryColor,
                width: 2,
              ),
              borderRadius: BorderRadius.circular(AppRadius.numeric),
            ),
            errorBorder: OutlineInputBorder(
              borderSide: const BorderSide(color: StatusColors.red, width: 1),
              borderRadius: BorderRadius.circular(AppRadius.numeric),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderSide: const BorderSide(color: StatusColors.red, width: 2),
              borderRadius: BorderRadius.circular(AppRadius.numeric),
            ),
            errorStyle: const TextStyle(
              color: StatusColors.red,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }
}
