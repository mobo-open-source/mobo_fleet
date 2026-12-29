import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../forms/mobo_dropdown_option_tile.dart';
import '../icons/dropdown_arrow.dart';

/// Status/stage selector for a form — the mobile equivalent of Odoo's
/// statusbar widget (e.g. New > Running > Expired > Cancelled), shown as a
/// labelled dropdown field like the other form fields. [options] should be
/// the `[value, label]` pairs straight from the model's own selection field
/// (see `fields_get`), so labels always match whatever this Odoo instance
/// defines. Picking a different entry calls [onSelect] with its raw value.
class OdooStatusBar extends StatelessWidget {
  final List<List<dynamic>> options;
  final String? currentValue;
  final bool isDarkTheme;
  final bool isUpdating;
  final ValueChanged<String> onSelect;

  /// Heading above the field, like the other form fields' labels.
  final String label;

  const OdooStatusBar({
    super.key,
    required this.options,
    required this.currentValue,
    required this.isDarkTheme,
    required this.onSelect,
    this.isUpdating = false,
    this.label = 'Status',
  });

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: isDarkTheme ? Colors.white : Colors.grey.shade500,
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(builder: _buildField),
      ],
    );
  }

  Widget _buildField(BuildContext context, BoxConstraints constraints) {
    final current = options.cast<List<dynamic>?>().firstWhere(
      (o) => o![0].toString() == currentValue,
      orElse: () => null,
    );
    final textColor = isDarkTheme ? Colors.white : Colors.black87;

    return PopupMenuButton<String>(
      enabled: !isUpdating,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      constraints: BoxConstraints(
        minWidth: constraints.maxWidth,
        maxWidth: constraints.maxWidth,
      ),

      /// Same panel as the other dropdown lists: surface fill, hairline
      /// border, radius 12, rows from [MoboDropdownOptionTile].
      color: AppTheme.surface(isDarkTheme),
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: AppTheme.cardBorder(isDarkTheme)),
      ),
      onSelected: (value) {
        if (value != currentValue) onSelect(value);
      },
      itemBuilder: (context) => [
        for (final o in options)
          PopupMenuItem<String>(
            value: o[0].toString(),
            padding: EdgeInsets.zero,
            height: 40,
            child: MoboDropdownOptionTile(
              title: o[1].toString(),
              isSelected: o[0].toString() == currentValue,
              onTap: () => Navigator.pop(context, o[0].toString()),
            ),
          ),
      ],
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AppTheme.inputFill(isDarkTheme),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                current == null ? 'Select status' : current[1].toString(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ),
            if (isUpdating)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.primaryColor,
                ),
              )
            else
              DropdownArrow(isDark: isDarkTheme),
          ],
        ),
      ),
    );
  }
}
