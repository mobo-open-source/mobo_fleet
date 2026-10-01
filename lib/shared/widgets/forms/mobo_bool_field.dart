import 'package:flutter/material.dart';

import '../toggles/mobo_checkbox.dart';
import 'field_label.dart';

/// A form-row field that pairs a label with a [MoboCheckbox].
///
/// Tapping anywhere in the row toggles the value — the same boolean-toggle
/// pattern used across create/edit forms (e.g. "Warranty", "Is Company").
///
/// [label]      required field label text.
/// [value]      current bool value.
/// [onChanged]  callback; pass null to make the field read-only/disabled.
/// [isRequired] appends the §6 red `" *"` marker to the label when true.
class MoboBoolField extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool isRequired;

  const MoboBoolField({
    super.key,
    required this.label,
    required this.value,
    this.onChanged,
    this.isRequired = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: buildFieldLabel(
                label,
                isRequired: isRequired,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: onChanged == null
                      ? (isDark ? Colors.white38 : Colors.black38)
                      : (isDark ? Colors.white : Colors.black87),
                ),
              ),
            ),
            const SizedBox(width: 12),
            MoboCheckbox(
              value: value,
              onChanged: onChanged,
              size: 22,
              radius: 6,
            ),
          ],
        ),
      ),
    );
  }
}
