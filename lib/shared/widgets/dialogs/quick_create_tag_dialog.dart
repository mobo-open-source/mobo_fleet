import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import 'common_dialog.dart';

/// Odoo's standard kanban tag-color swatches (index 0 = "No color"), so a
/// tag created here looks the same back in the Odoo desktop UI.
const List<Color> odooTagColors = [
  Color(0xFFBDBDBD), // 0 No color
  Color(0xFFE06666), // 1 Red
  Color(0xFFF6A82C), // 2 Orange
  Color(0xFFF2D02C), // 3 Yellow
  Color(0xFF63C4B7), // 4 Cyan
  Color(0xFF9A6FC0), // 5 Purple
  Color(0xFFD3A489), // 6 Almond
  Color(0xFF2AA6A0), // 7 Teal
  Color(0xFF5B8FE0), // 8 Blue
  Color(0xFFC26E9A), // 9 Raspberry
  Color(0xFF6BAE58), // 10 Green
  Color(0xFF9370B8), // 11 Violet
];

/// Quick "create new tag" prompt (name + color swatch), reusing the app's
/// existing [CommonDialog] shell rather than a bespoke one. Returns
/// `{'name': String, 'color': int}` on Create, `null` on Cancel.
Future<Map<String, dynamic>?> showCreateTagDialog(
  BuildContext context, {
  String title = 'New Tag',
}) {
  final controller = TextEditingController();
  int selectedColor = 0;

  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          return CommonDialog(
            title: title,
            showInput: true,
            controller: controller,
            inputHint: 'Tag name',
            body: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: List.generate(odooTagColors.length, (i) {
                final isSelected = selectedColor == i;
                return GestureDetector(
                  onTap: () => setState(() => selectedColor = i),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: odooTagColors[i],
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.primaryColor
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : null,
                  ),
                );
              }),
            ),
            primaryLabel: 'Create',
            onPrimary: () {
              final name = controller.text.trim();
              if (name.isEmpty) return;
              Navigator.of(ctx).pop({'name': name, 'color': selectedColor});
            },
            secondaryLabel: 'Cancel',
            onSecondary: () => Navigator.of(ctx).pop(null),
          );
        },
      );
    },
  );
}
