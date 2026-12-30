import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/theme/app_theme.dart';
import '../toggles/mobo_checkbox.dart';
import 'field_label.dart';

/// Multi-select form field — e.g. vehicle tags.
///
/// The closed field shows the selected values as pale-primary pill chips with a
/// removal `×`; opening it reveals a panel with a search box, a "Done" action
/// and square checkboxes — never the native round Material checkbox.
///
/// The panel is a floating overlay positioned under the field via
/// [CompositedTransformFollower], not a widget rendered inline in the
/// surrounding `Column`. It used to render as a plain `if (isOpen)
/// _buildPanel()` sibling of the closed field — which works visually, but
/// means opening the panel inserts a real, several-hundred-pixel-tall box
/// into the page's layout, so the card/form/scroll view containing it
/// visibly grows by that much every time it opens. An overlay floats above
/// the content instead, so opening and closing it never changes the size of
/// anything around it.
class MoboMultiSelectField<T> extends StatefulWidget {
  final String label;

  /// Appends the red required marker to [label].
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

  /// Deselect everything. Defaults to calling [onRemove] on each selection.
  final VoidCallback? onClearAll;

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
    this.maxVisibleChips = 2,
    this.emptyText = 'No data found',
    this.onCreateNew,
    this.createNewLabel,
    this.onClearAll,
  });

  @override
  State<MoboMultiSelectField<T>> createState() =>
      _MoboMultiSelectFieldState<T>();
}

class _MoboMultiSelectFieldState<T> extends State<MoboMultiSelectField<T>> {
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _fieldKey = GlobalKey();
  OverlayEntry? _overlayEntry;
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  /// Height of one option row (12px vertical padding + ~15px text line +
  /// the 1px separator) — used to cap the popup list to 4 rows.
  static const double _rowHeight = 41;

  /// Title + search box + Clear All / Done row.
  static const double _headerHeight = 128;

  /// Labels that were selected when the panel opened (or the search last
  /// changed). Options with these labels are listed first. Frozen on purpose:
  /// re-sorting on every tick would make a row jump out from under the finger
  /// that just tapped it, so a newly ticked option stays put until the panel
  /// is reopened.
  Set<String> _pinned = {};

  void _pinSelected() {
    _pinned = {for (final item in widget.selected) widget.labelBuilder(item)};
  }

  /// [MoboMultiSelectField.options] with the pinned (previously selected)
  /// ones first, otherwise in their original order.
  List<T> get _orderedOptions {
    final first = <T>[];
    final rest = <T>[];
    for (final item in widget.options) {
      (_pinned.contains(widget.labelBuilder(item)) ? first : rest).add(item);
    }
    return [...first, ...rest];
  }

  @override
  void didUpdateWidget(covariant MoboMultiSelectField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen == oldWidget.isOpen) {
      /// Still open: refresh the overlay's own content (new search results,
      /// a newly toggled chip, ...) without touching whether it's shown.
      ///
      /// This runs while the framework is still mid-build (e.g. a checkbox
      /// tap -> notifyListeners -> this Consumer rebuilding), and the
      /// overlay lives outside this element's subtree, so marking it dirty
      /// synchronously here throws "setState() called during build". Defer
      /// it to the next frame instead.
      if (widget.isOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _overlayEntry?.markNeedsBuild();
        });
      }
      return;
    }
    if (widget.isOpen) {
      _pinSelected();
      _showOverlay();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = _fieldKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 250),
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          );
        }
      });
    } else {
      _removeOverlay();
      _searchFocus.unfocus();
      if (_searchCtrl.text.isNotEmpty) {
        _searchCtrl.clear();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onSearch('');
        });
      }
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _showOverlay() {
    _removeOverlay();
    final renderBox =
        _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    final fieldWidth =
        renderBox?.size.width ?? MediaQuery.of(context).size.width;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        /// Re-read on every build: this builder depends on MediaQuery, so the
        /// overlay rebuilds when the keyboard opens/closes and the panel can
        /// move above the field when there's no room left below it.
        final media = MediaQuery.of(overlayContext);
        final box = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
        double spaceBelow = 300;
        double spaceAbove = 0;
        if (box != null && box.attached) {
          final top = box.localToGlobal(Offset.zero).dy;
          final bottom = top + box.size.height;
          spaceBelow =
              media.size.height - media.viewInsets.bottom - bottom - 12;
          spaceAbove = top - media.padding.top - 12;
        }
        final createRow =
            (widget.onCreateNew != null ? 41.0 : 0.0) + _headerHeight;
        final wantedList = _rowHeight * widget.options.length.clamp(1, 4);
        final needed = wantedList + createRow;
        final openUp = spaceBelow < needed && spaceAbove > spaceBelow;
        final available = (openUp ? spaceAbove : spaceBelow) - 8;
        final maxList = (available - createRow).clamp(_rowHeight, wantedList);

        return Stack(
          children: [
            /// Tapping anywhere outside the panel dismisses it — reusing
            /// `onTogglePanel` is correct here because it's a toggle: it only
            /// flips to closed while the panel (and therefore this barrier)
            /// is actually showing. Opaque, not translucent, so the SAME tap
            /// never also reaches whatever sits underneath.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTogglePanel,
              ),
            ),
            Positioned(
              width: fieldWidth,
              child: CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                targetAnchor: openUp ? Alignment.topLeft : Alignment.bottomLeft,
                followerAnchor: openUp
                    ? Alignment.bottomLeft
                    : Alignment.topLeft,
                offset: Offset(0, openUp ? -8 : 8),
                child: Material(
                  elevation: 12,
                  color: Colors.transparent,
                  shadowColor: Colors.black.withValues(alpha: 0.2),
                  child: _buildPanel(isDark, maxList),
                ),
              ),
            ),
          ],
        );
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _overlayEntry == null) return;
      final overlayState = Overlay.maybeOf(context);
      if (overlayState != null && overlayState.mounted) {
        overlayState.insert(_overlayEntry!);
      }
    });
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildFieldLabel(
          widget.label,
          isRequired: widget.isRequired,
          style: AppTheme.fieldLabelStyle(isDark),
        ),
        const SizedBox(height: 10),
        CompositedTransformTarget(
          link: _layerLink,
          child: _buildClosedField(isDark),
        ),
      ],
    );
  }

  /// Transparent border at rest, brand-colour border while open. The field
  /// doubles as the search box: chips plus a text input inside one container,
  /// so the popup needs no separate search field.
  Widget _buildClosedField(bool isDark) {
    return InkWell(
      key: _fieldKey,
      onTap: widget.onTogglePanel,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppTheme.inputFill(isDark),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: widget.isOpen ? AppTheme.primaryColor : Colors.transparent,
            width: widget.isOpen ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(child: _buildChips(isDark)),
            const SizedBox(width: 4),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTogglePanel,
              child: HugeIcon(
                icon: widget.isOpen
                    ? HugeIcons.strokeRoundedArrowUp01
                    : HugeIcons.strokeRoundedArrowDown01,
                size: 18,
                color: widget.isOpen
                    ? AppTheme.primaryColor
                    : AppTheme.secondaryLabelColor(isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Closed field: at most [MoboMultiSelectField.maxVisibleChips] chips, the
  /// rest collapsed into a "+N more" chip, all on one line.
  Widget _buildChips(bool isDark) {
    if (widget.selected.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(widget.hintText, style: AppTheme.fieldHintStyle(isDark)),
      );
    }
    final visible = widget.selected.take(widget.maxVisibleChips).toList();
    final overflow = widget.selected.length - visible.length;

    return Row(
      children: [
        for (final item in visible)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _chip(widget.labelBuilder(item), item),
            ),
          ),
        if (overflow > 0) _overflowChip(overflow, isDark),
      ],
    );
  }

  /// "+N more" as plain brand-coloured text — no pill behind it, so it reads
  /// as a link to the rest rather than as one more selected value.
  Widget _overflowChip(int overflow, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Text(
        '+$overflow more',
        maxLines: 1,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : AppTheme.primaryColor,
        ),
      ),
    );
  }

  /// Selected value chip: pale primary tint, 1px primary border, pill.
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
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppTheme.primaryColor,
              ),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () => widget.onRemove(item),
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

  Widget _buildPanelHeader(bool isDark) {
    final hasSelection = widget.selected.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.popupTitle,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.valueColor(isDark),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _searchCtrl,
            focusNode: _searchFocus,
            onChanged: (value) {
              _pinSelected();
              widget.onSearch(value);
            },
            cursorColor: AppTheme.primaryColor,
            style: TextStyle(fontSize: 14, color: AppTheme.valueColor(isDark)),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: isDark
                  ? Colors.grey[850]
                  : AppTheme.popupSearchFillLight,
              prefixIcon: const Icon(Icons.search, size: 20),
              prefixIconColor: Colors.grey,
              hintText: widget.searchHintText,
              hintStyle: TextStyle(
                fontSize: 14,
                color: AppTheme.hintColor(isDark),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: hasSelection ? _clearAll : null,
                style: _headerButtonStyle,
                child: Text(
                  'Clear All',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: hasSelection
                        ? AppTheme.valueColor(isDark)
                        : AppTheme.hintColor(isDark),
                  ),
                ),
              ),
              TextButton(
                onPressed: widget.onTogglePanel,
                style: _headerButtonStyle,
                child: const Text(
                  'Done',
                  style: TextStyle(
                    color: AppTheme.primaryColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static final ButtonStyle _headerButtonStyle = TextButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
    minimumSize: Size.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  void _clearAll() {
    if (widget.onClearAll != null) {
      widget.onClearAll!();
      return;
    }
    for (final item in List<T>.of(widget.selected)) {
      widget.onRemove(item);
    }
  }

  /// Popup panel: radius 16, header (title, search box, Clear All /
  /// Done), optional "Create new" row, then square-checkbox rows.
  Widget _buildPanel(bool isDark, double maxListHeight) {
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
          _buildPanelHeader(isDark),
          Divider(
            height: 1,
            color: isDark ? Colors.grey[700] : Colors.grey[200],
          ),
          if (widget.onCreateNew != null) ...[
            InkWell(
              /// Close the panel first: it lives in the root Overlay, which
              /// would otherwise paint on top of the create dialog the
              /// callback opens.
              onTap: () {
                if (widget.isOpen) widget.onTogglePanel();
                widget.onCreateNew!();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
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
                      widget.createNewLabel ?? 'Create new',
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
          if (widget.isLoading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (widget.options.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                widget.emptyText,
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.secondaryLabelColor(isDark),
                ),
              ),
            )
          else
            ConstrainedBox(
              /// Popup list only scrolls once it actually needs to: capped
              /// to 4 rows' worth of height, so 1-3 options size the panel to
              /// fit exactly (no leftover empty space) and 4+ options scroll
              /// instead of growing the panel unbounded.
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: Builder(
                builder: (context) {
                  final options = _orderedOptions;
                  return ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: options.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      color: isDark ? Colors.grey[800] : Colors.grey[100],
                    ),
                    itemBuilder: (context, index) {
                      final item = options[index];
                      final checked = widget.isSelected(item);

                      return InkWell(
                        onTap: () => widget.onToggle(item),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.labelBuilder(item),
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

                              /// Square checkbox, primary fill when checked.
                              MoboCheckbox(
                                value: checked,
                                onChanged: (_) => widget.onToggle(item),
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
