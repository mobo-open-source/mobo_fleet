import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../toggles/mobo_checkbox.dart';
import 'field_label.dart';

/// Multi-select form field (CLAUDE.md §7) — e.g. vehicle tags.
///
/// The closed field shows the selected values as pale-primary pill chips with a
/// removal `×`; opening it reveals a panel with a search box, a "Done" action
/// and square checkboxes — never the native round Material checkbox.
class MoboMultiSelectField<T> extends StatelessWidget {
  final String label;

  /// Appends the §6 red required marker to [label].
  final bool isRequired;

  /// Title shown at the top of the open panel, e.g. "Select Tags".
  final String popupTitle;

  /// Shown in the closed field while nothing is selected.
  final String hintText;
  final String searchHintText;

  final List<T> selected;
  final List<T> options;
  final String Function(T item) labelBuilder;
  final bool Function(T item) isSelected;

  /// Add or remove one option.
  final void Function(T item) onToggle;

  /// Remove one already-selected value from its chip.
  final void Function(T item) onRemove;

  /// Open/close the panel.
  final VoidCallback onTogglePanel;
  final bool isOpen;
  final bool isLoading;
  final ValueChanged<String> onSearch;

  /// How many chips to render before collapsing the rest into "+N more".
  final int maxVisibleChips;
  final String emptyText;

  /// When set, shows a persistent "+ Create new" row in the open panel
  /// (above the results, not just on an empty search) so a value missing
  /// from Odoo can be added without leaving this field.
  final VoidCallback? onCreateNew;
  final String? createNewLabel;

  const MoboMultiSelectField({
    super.key,
    required this.label,
    required this.selected,
    required this.options,
    required this.labelBuilder,
    required this.isSelected,
    required this.onToggle,
    required this.onRemove,
    required this.onTogglePanel,
    required this.isOpen,
    required this.onSearch,
    this.isRequired = false,
    this.popupTitle = 'Select',
    this.hintText = 'None selected',
    this.searchHintText = 'Search...',
    this.isLoading = false,
    this.maxVisibleChips = 6,
    this.emptyText = 'No data found',
    this.onCreateNew,
    this.createNewLabel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildFieldLabel(
          label,
          isRequired: isRequired,
          style: AppTheme.fieldLabelStyle(isDark),
        ),
        const SizedBox(height: 10),
        _buildClosedField(isDark),
        if (isOpen) ...[const SizedBox(height: 8), _buildPanel(isDark)],
      ],
    );
  }

  /// §7 — the multi-select field keeps a visible border when not focused, and
  /// switches to the brand colour while its panel is open.
  Widget _buildClosedField(bool isDark) {
    return InkWell(
      onTap: onTogglePanel,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppTheme.inputFill(isDark),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: isOpen
                ? AppTheme.primaryColor
                : (isDark ? Colors.grey[700]! : Colors.grey[300]!),
            width: isOpen ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: selected.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        hintText,
                        style: AppTheme.fieldHintStyle(isDark),
                      ),
                    )
                  : _buildChips(isDark),
            ),
            const SizedBox(width: 4),
            Icon(
              isOpen ? Icons.arrow_drop_up : Icons.arrow_drop_down,
              color: isOpen
                  ? AppTheme.primaryColor
                  : AppTheme.secondaryLabelColor(isDark),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChips(bool isDark) {
    final visible = selected.take(maxVisibleChips).toList();
    final overflow = selected.length - visible.length;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final item in visible) _chip(labelBuilder(item), item),
        if (overflow > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[700] : Colors.grey[200],
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              '+$overflow more',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.grey[200] : Colors.grey[700],
              ),
            ),
          ),
      ],
    );
  }

  /// §7 — selected value chip: pale primary tint, 1px primary border, pill.
  Widget _chip(String text, T item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.primaryTint,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: AppTheme.primaryColor.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.primaryColor,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () => onRemove(item),
            child: const Icon(
              Icons.close,
              size: 14,
              color: AppTheme.primaryColor,
            ),
          ),
        ],
      ),
    );
  }

  /// §7 — popup panel: radius 16, header with a bottom border and a primary
  /// "Done" action, then square-checkbox rows.
  Widget _buildPanel(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isDark ? Colors.grey[700]! : Colors.grey[200]!,
        ),
        boxShadow: AppShadows.panel(isDark),
      ),
      clipBehavior: Clip.hardEdge,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  popupTitle,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.valueColor(isDark),
                  ),
                ),
                const SizedBox(height: 10),

                /// §7 — popup search box.
                TextField(
                  onChanged: onSearch,
                  cursorColor: AppTheme.primaryColor,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppTheme.valueColor(isDark),
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: isDark
                        ? Colors.grey[850]
                        : AppTheme.popupSearchFillLight,
                    prefixIcon: const Icon(Icons.search, size: 20),
                    prefixIconColor: Colors.grey,
                    hintText: searchHintText,
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: AppTheme.hintColor(isDark),
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.numeric),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.numeric),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      borderSide: const BorderSide(
                        color: AppTheme.primaryColor,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onTogglePanel,
                    child: const Text(
                      'Done',
                      style: TextStyle(
                        color: AppTheme.primaryColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: isDark ? Colors.grey[700] : Colors.grey[200],
          ),
          if (onCreateNew != null) ...[
            InkWell(
              onTap: onCreateNew,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.add_circle_outline,
                      size: 18,
                      color: AppTheme.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      createNewLabel ?? 'Create new',
                      style: const TextStyle(
                        color: AppTheme.primaryColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Divider(
              height: 1,
              color: isDark ? Colors.grey[700] : Colors.grey[200],
            ),
          ],
          if (isLoading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (options.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                emptyText,
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.secondaryLabelColor(isDark),
                ),
              ),
            )
          else
            ConstrainedBox(
              /// §7 — popup list is capped so the sheet stays usable.
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: options.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  color: isDark ? Colors.grey[800] : Colors.grey[100],
                ),
                itemBuilder: (context, index) {
                  final item = options[index];
                  final checked = isSelected(item);

                  return InkWell(
                    onTap: () => onToggle(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              labelBuilder(item),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: checked
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: checked
                                    ? AppTheme.primaryColor
                                    : AppTheme.valueColor(isDark),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),

                          /// §7 — square checkbox, primary fill when checked.
                          MoboCheckbox(
                            value: checked,
                            onChanged: (_) => onToggle(item),
                            size: 22,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
