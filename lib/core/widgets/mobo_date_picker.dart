import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Themed wrapper around [showDatePicker] so every date picker in the app
/// uses the same primary colour (header, selection, today border) and
/// actually respects dark mode.
///
/// Several forms (add service/fuel log, add odometer log, add contract log,
/// vehicle details) used to each carry their own copy-pasted `showDatePicker`
/// theming block — and every one of those copies hardcoded `ColorScheme.light`
/// unconditionally, so the date picker rendered in light colours even when
/// the rest of the app was in dark mode. Routing them all through this one
/// wrapper fixes that once instead of in four places.
class MoboDatePicker {
  static Future<DateTime?> show({
    required BuildContext context,
    DateTime? initialDate,
    DateTime? firstDate,
    DateTime? lastDate,
    String? helpText,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const primary = AppTheme.primaryColor;

    return showDatePicker(
      context: context,
      initialDate: initialDate ?? DateTime.now(),
      firstDate: firstDate ?? DateTime(2000),
      lastDate: lastDate ?? DateTime(2100),
      helpText: helpText,
      builder: (context, child) {
        final base = Theme.of(context);
        return Theme(
          data: base.copyWith(
            colorScheme: base.colorScheme.copyWith(
              primary: primary,
              onPrimary: Colors.white,
              surface: AppTheme.surface(isDark),
              onSurface: isDark ? Colors.white : Colors.black,
            ),
            datePickerTheme: DatePickerThemeData(
              backgroundColor: AppTheme.surface(isDark),
              headerBackgroundColor: primary,
              headerForegroundColor: Colors.white,
              dividerColor: Colors.transparent,
              dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) return primary;
                return Colors.transparent;
              }),
              dayForegroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return Colors.white;
                }
                return isDark ? Colors.white : Colors.black;
              }),
              todayBorder: const BorderSide(color: primary, width: 1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(foregroundColor: primary),
            ),
          ),
          child: child!,
        );
      },
    );
  }
}
