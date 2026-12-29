import 'package:flutter/material.dart';
import 'package:mobo_projects/shared/widgets/icons/dropdown_arrow.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../core/utils/app_date.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/mobo_date_picker.dart';
import 'field_label.dart';

/// Labeled date-picker field that taps to open [MoboDatePicker].
///
/// Features:
/// - Label with optional red [isRequired] star
/// - Grey-filled container matching other mobo form fields
/// - Calendar icon prefix, formatted display ('dd/MM/yyyy')
/// - Optional clear (×) button via [clearable]
class MoboDateField extends StatelessWidget {
  final String label;
  final bool isRequired;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final String hintText;
  final bool isDark;
  final bool clearable;
  final DateTime? firstDate;
  final DateTime? lastDate;

  const MoboDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.isDark,
    this.isRequired = false,
    this.hintText = 'Select date',
    this.clearable = false,
    this.firstDate,
    this.lastDate,
  });

  Future<void> _pick(BuildContext context) async {
    /// Keep the opening date inside [firstDate]/[lastDate] — a bound that
    /// excludes today (e.g. a future start date) would otherwise trip the
    /// picker's initialDate assertion.
    var initial = value ?? DateTime.now();
    if (firstDate != null && initial.isBefore(firstDate!)) initial = firstDate!;
    if (lastDate != null && initial.isAfter(lastDate!)) initial = lastDate!;
    final picked = await MoboDatePicker.show(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(),
        const SizedBox(height: 8),
        _buildDateBox(context),
      ],
    );
  }

  Widget _buildLabel() {
    return buildFieldLabel(
      label,
      isRequired: isRequired,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: isDark ? Colors.white70 : const Color(0xFF7F7F7F),
      ),
    );
  }

  Widget _buildDateBox(BuildContext context) {
    final hasValue = value != null;
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AppTheme.inputFill(isDark),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            HugeIcon(
              icon: HugeIcons.strokeRoundedCalendar03,
              size: 20,
              color: isDark ? Colors.grey[400]! : Colors.grey[600]!,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                hasValue ? AppDate.format(value) : hintText,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: hasValue
                      ? (isDark ? Colors.white : Colors.black)
                      : (isDark ? Colors.grey[400]! : Colors.grey[600]!),
                  fontStyle: FontStyle.normal,
                ),
              ),
            ),
            if (clearable && hasValue)
              GestureDetector(
                onTap: () => onChanged(null),
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedCancel01,
                  size: 18,
                  color: isDark ? Colors.grey[500]! : Colors.grey[400]!,
                ),
              )
            else
              DropdownArrow(isDark: isDark),
          ],
        ),
      ),
    );
  }
}
