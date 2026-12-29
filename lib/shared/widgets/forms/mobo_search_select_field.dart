import 'package:flutter/material.dart';
import 'package:mobo_projects/shared/widgets/icons/dropdown_arrow.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/theme/app_theme.dart';
import 'field_label.dart';
import 'mobo_dropdown_option_tile.dart';

/// Labeled search-to-select field — e.g. "Select Vehicle",
/// "Select Driver" in the add/edit forms.
///
/// The options panel is a floating overlay positioned under the field via
/// [CompositedTransformFollower], not a widget rendered inline in the
/// surrounding `Column`. Three separate copies of this field used to each
/// render their open panel as a plain `if (showDropdown) Container(height:
/// 200, ...)` sibling of the text field — which works visually, but means
/// opening the dropdown inserts a real 200px-tall box into the page's
/// layout, so the card/form/scroll view containing it visibly grows by that
/// much every time it opens. An overlay floats above the content instead,
/// so opening and closing it never changes the size of anything around it.
class MoboSearchSelectField<T> extends StatefulWidget {
  final String subText;
  final List<List<dynamic>>? leadingIcon;
  final TextEditingController controller;
  final VoidCallback onFieldTap;
  final ValueChanged<String> onSearch;
  final String hintText;
  final List<List<dynamic>> dropdownIcon;

  /// Whether the panel should be showing — driven by the caller's own
  /// provider state (e.g. `provider.showVehicleList`), same as before.
  final bool showDropdown;
  final bool isLoading;
  final List<T> items;
  final String Function(T item) titleBuilder;
  final String Function(T item)? subtitleBuilder;
  final Widget Function(T item)? leadingBuilder;
  final void Function(T item) onItemTap;
  final String emptyText;
  final bool isDarkTheme;
  final bool isRequired;

  /// Marks the current value so it reads in the brand colour with a
  /// trailing check, like the rest of the app's dropdowns.
  final bool Function(T item)? isItemSelected;

  /// When set, shows a persistent "+ Create new" row above the results so a
  /// value missing from Odoo can be added without leaving this form.
  final VoidCallback? onCreateNew;
  final String? createNewLabel;

  /// Called when the user scrolls to (near) the end of the results, so the
  /// caller can fetch the next page. Left null, the list simply ends. The
  /// caller must ignore repeat calls while a page is already loading and when
  /// it knows there is nothing more.
  final VoidCallback? onLoadMore;

  /// Shows a small spinner row after the last result while the next page loads.
  final bool isLoadingMore;

  const MoboSearchSelectField({
    super.key,
    required this.subText,
    this.leadingIcon,
    required this.controller,
    required this.onFieldTap,
    required this.onSearch,
    required this.hintText,
    required this.dropdownIcon,
    required this.showDropdown,
    required this.isLoading,
    required this.items,
    required this.titleBuilder,
    this.subtitleBuilder,
    this.leadingBuilder,
    required this.onItemTap,
    this.emptyText = 'No data found',
    required this.isDarkTheme,
    this.isRequired = false,
    this.isItemSelected,
    this.onCreateNew,
    this.createNewLabel,
    this.onLoadMore,
    this.isLoadingMore = false,
  });

  @override
  State<MoboSearchSelectField<T>> createState() =>
      _MoboSearchSelectFieldState<T>();
}

class _MoboSearchSelectFieldState<T> extends State<MoboSearchSelectField<T>> {
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _fieldKey = GlobalKey();
  OverlayEntry? _overlayEntry;

  static const double _maxPanelHeight = 260;

  /// How close to the end of the results (px) counts as "reached the end".
  static const double _loadMoreThreshold = 80;

  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    if (widget.onLoadMore == null || !_scroll.hasClients) return;
    if (_scroll.position.extentAfter <= _loadMoreThreshold) {
      widget.onLoadMore!();
    }
  }

  @override
  void didUpdateWidget(covariant MoboSearchSelectField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showDropdown == oldWidget.showDropdown) {
      /// Still open: refresh the overlay's own content (new search results,
      /// loading state, ...) without touching whether it's shown.
      ///
      /// This runs while the framework is still mid-build (e.g. a search
      /// keystroke -> notifyListeners -> this Consumer rebuilding), and the
      /// overlay lives outside this element's subtree, so marking it dirty
      /// synchronously here throws "setState() called during build". Defer
      /// it to the next frame instead.
      if (widget.showDropdown) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _overlayEntry?.markNeedsBuild();
        });
      }
      return;
    }
    if (widget.showDropdown) {
      _showOverlay();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _fieldKey.currentContext;
        if (mounted && ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 250),
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          );
        }
      });
    } else {
      _removeOverlay();
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    _scroll.dispose();
    super.dispose();
  }

  void _showOverlay() {
    _removeOverlay();
    final renderBox =
        _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    final fieldWidth =
        renderBox?.size.width ?? MediaQuery.of(context).size.width;

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        /// Depends on MediaQuery, so it rebuilds when the keyboard opens or
        /// closes: the panel is sized to the room left above the keyboard and
        /// flips above the field when there's more space there.
        final media = MediaQuery.of(overlayContext);
        final box = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
        double spaceBelow = 260;
        double spaceAbove = 0;
        if (box != null && box.attached) {
          final top = box.localToGlobal(Offset.zero).dy;
          final bottom = top + box.size.height;
          spaceBelow =
              media.size.height - media.viewInsets.bottom - bottom - 12;
          spaceAbove = top - media.padding.top - 12;
        }
        final estimated = widget.items.isEmpty || widget.isLoading
            ? 72.0
            : (widget.items.length * 60.0).clamp(72.0, _maxPanelHeight);
        final openUp = spaceBelow < estimated && spaceAbove > spaceBelow;
        final panelHeight = ((openUp ? spaceAbove : spaceBelow) - 4).clamp(
          72.0,
          _maxPanelHeight,
        );

        return Stack(
          children: [
            /// Tapping anywhere outside the panel dismisses it — reusing
            /// `onFieldTap` is correct here because it's a toggle. Opaque, not
            /// translucent, so the SAME tap never also reaches the widget
            /// underneath.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onFieldTap,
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
                offset: Offset(0, openUp ? -4 : 4),
                child: _buildPanel(panelHeight),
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

  Widget _buildPanel(double height) {
    final isDarkTheme = widget.isDarkTheme;

    /// Snapshot: the list is laid out after this build, and `widget.items`
    /// can be replaced by a search response in between — indexing the live
    /// list with the old `itemCount` throws a RangeError.
    final items = widget.items;
    return Material(
      elevation: 8,
      color: Colors.transparent,
      child: Container(
        constraints: BoxConstraints(maxHeight: height),
        decoration: BoxDecoration(
          color: AppTheme.surface(isDarkTheme),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppTheme.cardBorder(isDarkTheme)),
        ),
        clipBehavior: Clip.hardEdge,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.onCreateNew != null) ...[
              InkWell(
                /// Close the panel first so the root Overlay doesn't paint
                /// over the create dialog the callback opens.
                onTap: () {
                  if (widget.showDropdown) widget.onFieldTap();
                  widget.onCreateNew!();
                },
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
              Divider(height: 1, color: AppTheme.cardBorder(isDarkTheme)),
            ],

            /// Content-sized: the panel grows/shrinks with the result count
            /// (up to the available height) instead of a fixed box.
            Flexible(
              child: widget.isLoading
                  ? const SizedBox(
                      height: 72,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : items.isEmpty
                  ? SizedBox(
                      height: 72,
                      child: Center(
                        child: Text(
                          widget.emptyText,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: _scroll,
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: items.length + (widget.isLoadingMore ? 1 : 0),
                      separatorBuilder: (_, __) => const SizedBox(height: 5),
                      itemBuilder: (context, index) {
                        /// The row after the last result: next page loading.
                        if (index >= items.length) {
                          return const SizedBox(
                            height: 44,
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          );
                        }
                        final item = items[index];
                        return MoboDropdownOptionTile(
                          onTap: () => widget.onItemTap(item),
                          isSelected:
                              widget.isItemSelected?.call(item) ?? false,
                          leading: widget.leadingBuilder?.call(item),
                          title: widget.titleBuilder(item),
                          subtitle: widget.subtitleBuilder?.call(item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDarkTheme = widget.isDarkTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildFieldLabel(
          widget.subText,
          isRequired: widget.isRequired,
          style: TextStyle(
            fontSize: 14,
            color: isDarkTheme
                ? Colors.white
                : AppTheme.secondaryLabelColor(isDarkTheme),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        CompositedTransformTarget(
          link: _layerLink,
          child: TextFormField(
            key: _fieldKey,
            controller: widget.controller,
            onTap: widget.onFieldTap,
            onChanged: widget.onSearch,
            style: AppTheme.fieldValueStyle(isDarkTheme),
            decoration: InputDecoration(
              prefixIcon: widget.leadingIcon == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: HugeIcon(
                        icon: widget.leadingIcon!,
                        color: isDarkTheme
                            ? Colors.white
                            : AppTheme.secondaryLabelColor(isDarkTheme),
                        size: 22,
                      ),
                    ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 44,
                minHeight: 44,
              ),
              suffixIcon: GestureDetector(
                onTap: widget.onFieldTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownArrow(
                    isDark: isDarkTheme,

                    /// `dropdownIcon` is the up arrow while the list is open.
                    open: identical(
                      widget.dropdownIcon,
                      HugeIcons.strokeRoundedArrowUp01,
                    ),
                  ),
                ),
              ),
              suffixIconConstraints: const BoxConstraints(
                minWidth: 44,
                minHeight: 44,
              ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 14,
                horizontal: 12,
              ),
              hintText: widget.hintText,
              hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
              filled: true,
              fillColor: AppTheme.inputFill(isDarkTheme),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: const BorderSide(
                  color: AppTheme.primaryColor,
                  width: 2,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
