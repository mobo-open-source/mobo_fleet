import 'package:flutter/material.dart';
import 'package:mobo_projects/shared/widgets/icons/dropdown_arrow.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/app_theme.dart';
import 'field_label.dart';

/// Labeled single-select searchable field matching the mobo design system.
///
/// Uses `flutter_typeahead` for a search-in-field pattern — type directly
/// into the field itself instead of opening a separate popup with its own
/// search box (the older `DropdownButtonFormField`/`DropdownSearch` pattern
/// this replaces). This is also the app's one shared replacement for every
/// screen's own hand-rolled `commonTypeAhead`-style helper: those duplicated
/// the same `TypeAheadField` wiring per file and, missing a
/// `decorationBuilder`, rendered their suggestions list with
/// flutter_typeahead's bare default styling (no radius, no shadow, none of
/// this app's tokens) instead of matching the rest of the app's popups.
///
/// Two search modes:
/// - **Local** (default): filters [items], a fully in-memory list, as the
///   user types.
/// - **Remote**: pass [remoteSearch] (e.g. an Odoo `search_read` keyed off
///   the query) to search server-side per keystroke instead — appropriate
///   when the full set of options is too large to load up front. [items]
///   is ignored in this mode.
class MoboSearchDropdownField<T> extends StatefulWidget {
  final String label;
  final bool isRequired;
  final T? selectedItem;
  final List<T> items;
  final String Function(T) displayText;
  final ValueChanged<T?> onChanged;
  final String hintText;
  final bool isDark;
  final bool isLoading;
  final Widget Function(T item)? selectedBadgeBuilder;

  /// Switches to remote-search mode (see class docs) when set.
  final Future<List<T>> Function(String query)? remoteSearch;

  /// Remote mode only: fetches the NEXT page of results for [query], skipping
  /// the [offset] records the server has already handed over. Called when the
  /// list is scrolled to its end, so more than one page of options can be
  /// reached without typing. Left null, the list ends after the first page.
  /// A page shorter than [pageSize] means there is nothing more to load.
  final Future<List<T>> Function(String query, int offset)? remoteSearchMore;

  /// How many records one page holds; a full page is what signals "there may
  /// be more". Must match the page size [remoteSearch] fetches with.
  final int pageSize;

  /// Overrides the default plain-text-plus-checkmark suggestion row — e.g.
  /// a `MoboDropdownOptionTile` with its own leading avatar/icon/subtitle.
  final Widget Function(BuildContext context, T item)? itemBuilder;

  /// Constant icon shown at the start of the field itself (not per-item),
  /// e.g. a car icon on a "Search Vehicle" field. Distinct from
  /// [selectedBadgeBuilder], which replaces the whole idle field with a
  /// badge once something is selected.
  final Widget? leadingIcon;

  /// When set, shows a "+" trailing action on the field for adding a value
  /// missing from the search results without leaving this form (e.g.
  /// "Create new service type").
  final Future<void> Function()? onCreateNew;
  final String? createNewTooltip;

  /// Lets a caller that already owns a [TextEditingController] for this
  /// field (e.g. a provider that writes the selection's display text into
  /// it directly, has its own `addListener` validation, and/or feeds a
  /// "discard changes?" dirty-check off its `.text`) keep using it as the
  /// single source of truth for what's displayed, instead of this widget
  /// maintaining a second, disconnected one from [selectedItem]. While
  /// focused, typing is untouched — this controller still owns every
  /// keystroke; [selectedItem] only affects `itemBuilder`'s highlighting and
  /// result ordering. On blur, though, it's still restored to
  /// [selectedItem]'s display text (or cleared) if left showing anything
  /// else, same as an owned controller — see [_handleFocusChange].
  final TextEditingController? controller;

  const MoboSearchDropdownField({
    super.key,
    required this.label,
    this.items = const [],
    required this.displayText,
    required this.onChanged,
    required this.isDark,
    this.selectedItem,
    this.isRequired = false,
    this.hintText = 'Select...',
    this.isLoading = false,
    this.selectedBadgeBuilder,
    this.remoteSearch,
    this.remoteSearchMore,
    this.pageSize = 20,
    this.itemBuilder,
    this.leadingIcon,
    this.onCreateNew,
    this.createNewTooltip,
    this.controller,
  });

  @override
  State<MoboSearchDropdownField<T>> createState() =>
      _MoboSearchDropdownFieldState<T>();
}

class _MoboSearchDropdownFieldState<T>
    extends State<MoboSearchDropdownField<T>> {
  late final TextEditingController _ctrl =
      widget.controller ?? TextEditingController();
  final _focusNode = FocusNode();
  final _suggestionsController = SuggestionsController<T>();

  /// Paging state for [MoboSearchDropdownField.remoteSearchMore]: what is
  /// currently listed, the query it came from, how many records the server
  /// has returned for it (the next offset), and whether more may remain.
  final ScrollController _listScroll = ScrollController();
  final ValueNotifier<bool> _loadingMore = ValueNotifier<bool>(false);
  List<T> _remoteItems = <T>[];
  String _remoteQuery = '';
  int _remoteFetched = 0;
  bool _hasMore = false;

  /// Bumped by every fresh search so a page still in flight for an older
  /// query is dropped instead of being appended to the new list.
  int _remoteGeneration = 0;

  static const double _loadMoreThreshold = 80;

  /// Only true when this widget created [_ctrl] itself — an externally
  /// supplied one is the caller's to dispose, and its own validation (if
  /// any) already owns deciding what happens to half-typed text on blur, so
  /// none of the [_syncText]/blur-snapback logic below applies to it either.
  bool get _ownsController => widget.controller == null;

  /// Tracks whatever text is actually "valid" right now (the current
  /// selection's display text, or ''), updated synchronously by _syncText
  /// and onSelected. Restoring on blur from this instead of from
  /// widget.selectedItem avoids a race with onSelected's own unfocus() call,
  /// which fires before the parent's setState has rebuilt this widget with
  /// the new selectedItem. Unused when [_ownsController] is false.
  String _lastValidText = '';

  @override
  void initState() {
    super.initState();
    if (_ownsController) _syncText(widget.selectedItem);
    _focusNode.addListener(_handleFocusChange);
    _listScroll.addListener(_onListScroll);
  }

  @override
  void didUpdateWidget(MoboSearchDropdownField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ownsController && widget.selectedItem != oldWidget.selectedItem) {
      _syncText(widget.selectedItem);
    }
  }

  void _handleFocusChange() {
    /// Focus handed back to this field while its page is closing or covered
    /// (a pop, a dialog) would pop the suggestion list open on a screen the
    /// user is leaving — refuse it.
    if (_focusNode.hasFocus && mounted) {
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) {
        _focusNode.unfocus();
        _suggestionsController.close();
        return;
      }
    }

    /// Field lost focus without a new selection being made (e.g. the user
    /// picked an item, then backspaced into its text, then tapped away) —
    /// snap back to the real value instead of leaving whatever half-typed
    /// text behind. An owned controller restores from [_lastValidText]
    /// (set by [_syncText]); an externally owned one has no such cache (its
    /// owner never calls [_syncText]), so it's recomputed here from
    /// [widget.selectedItem] — still correct, since the parent's provider is
    /// what keeps that in sync with the controller's text in the first place.
    if (!_focusNode.hasFocus) {
      if (_ownsController) {
        if (_ctrl.text != _lastValidText) _ctrl.text = _lastValidText;
      } else if (widget.selectedItem != null) {
        /// `selectedItem` is stale right now (onSelected unfocuses before the
        /// parent rebuilds), so check it after the next frame instead. With
        /// no `selectedItem` the owner manages the text itself (e.g. edit
        /// mode loading a saved value) and it is left alone.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _focusNode.hasFocus) return;
          final item = widget.selectedItem;
          if (item == null) return;
          final text = widget.displayText(item);
          if (_ctrl.text != text) _ctrl.text = text;
        });
      }
    }

    /// Rebuild so the field can swap between the idle badge display and the
    /// real search box as focus changes (see selectedBadgeBuilder below).
    if (mounted) setState(() {});
  }

  /// Drops focus/suggestions around the create dialog: otherwise closing it
  /// hands focus back to this field, which reopens the list, and the next tap
  /// lands on its first row — silently replacing the value just created.
  Future<void> _handleCreateNew() async {
    _focusNode.unfocus();
    _suggestionsController.close();

    /// Closing the dialog restores focus to this field, which reopened the
    /// list and re-ran a search while the new record was still being created
    /// — racing with (and sometimes overwriting) the auto-selection. Refuse
    /// focus until the whole create flow has finished.
    _focusNode.canRequestFocus = false;
    try {
      await widget.onCreateNew?.call();
    } finally {
      if (mounted) {
        _focusNode.unfocus();
        _suggestionsController.close();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _focusNode.canRequestFocus = true;

          /// Re-assert the text of whatever the caller selected during the
          /// create (an externally owned controller isn't synced by
          /// [didUpdateWidget]).
          final item = widget.selectedItem;
          if (item != null) {
            final text = widget.displayText(item);
            if (_ctrl.text != text) _ctrl.text = text;
            _lastValidText = text;
          }
        });
      }
    }
  }

  void _syncText(T? item) {
    final text = item != null ? widget.displayText(item) : '';
    _ctrl.text = text;
    _lastValidText = text;
  }

  /// Clears the current selection and reopens the dropdown with the full
  /// item list, instead of just leaving the field empty and closed. In
  /// remote-search mode there's no full list to hand over up front — opening
  /// is enough, since that alone makes `TypeAheadField` re-run
  /// [MoboSearchDropdownField.remoteSearch] with the now-empty query.
  void _clearAndReopen() {
    _ctrl.clear();
    _lastValidText = '';
    widget.onChanged(null);
    _focusNode.requestFocus();
    _suggestionsController.open();
    if (widget.remoteSearch == null) {
      _suggestionsController.suggestions = widget.items;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    if (_ownsController) _ctrl.dispose();
    _focusNode.dispose();
    _suggestionsController.dispose();
    _listScroll.dispose();
    _loadingMore.dispose();
    super.dispose();
  }

  Future<List<T>> _search(String pattern) async {
    final term = pattern.trim().toLowerCase();
    final selectedText = widget.selectedItem != null
        ? widget.displayText(widget.selectedItem as T).trim().toLowerCase()
        : '';

    /// Tapping a field that already has a selection re-triggers the search
    /// with whatever text is currently shown — which is that same selected
    /// item's own display text. Treat that the same as an empty query so it
    /// shows every option (with the current pick highlighted below) instead
    /// of filtering the list down to just the one item already chosen.
    final results = term.isEmpty || term == selectedText
        ? widget.items
        : widget.items
              .where(
                (item) => widget.displayText(item).toLowerCase().contains(term),
              )
              .toList();
    return _withSelectedFirst(results);
  }

  /// Remote-mode search. Tapping a field that already holds a selection
  /// re-runs the search with whatever text is shown — the selected item's own
  /// display text (e.g. "Renault/Clio"). Sent to the server as a literal
  /// query that matches nothing ("No data found"), so treat it as an empty
  /// query instead and list the options, like local mode already does.
  Future<List<T>> _remoteSearch(String pattern) {
    final selected = widget.selectedItem;
    final text = pattern.trim().toLowerCase();
    final selectedText = selected != null
        ? widget.displayText(selected).trim().toLowerCase()
        : _lastValidText.trim().toLowerCase();
    final isOwnText = text.isNotEmpty && text == selectedText;
    final query = isOwnText ? '' : pattern;

    /// A fresh search starts a new list: forget any paging from the last one.
    final generation = ++_remoteGeneration;
    _loadingMore.value = false;
    return widget.remoteSearch!(query).then((results) {
      if (generation == _remoteGeneration) {
        _remoteItems = List<T>.of(results);
        _remoteQuery = query;
        _remoteFetched = results.length;
        _hasMore =
            widget.remoteSearchMore != null &&
            results.length >= widget.pageSize;
      }
      return results;
    });
  }

  void _onListScroll() {
    if (!_hasMore || _loadingMore.value || !_listScroll.hasClients) return;
    if (_listScroll.position.extentAfter <= _loadMoreThreshold) {
      _loadMore();
    }
  }

  /// Fetches the next page and appends it to what is listed. A failure keeps
  /// the list as it is, so scrolling to the end again simply retries.
  Future<void> _loadMore() async {
    final generation = _remoteGeneration;
    _loadingMore.value = true;
    try {
      final next = await widget.remoteSearchMore!(_remoteQuery, _remoteFetched);
      if (!mounted || generation != _remoteGeneration) return;
      _remoteFetched += next.length;
      _hasMore = next.length >= widget.pageSize;
      _remoteItems = [..._remoteItems, ...next];
      _suggestionsController.suggestions = _remoteItems;
    } catch (_) {
      /// Retried by the next scroll to the end.
    } finally {
      if (mounted && generation == _remoteGeneration) {
        _loadingMore.value = false;
      }
    }
  }

  /// Moves the current selection to the front of the list, if present,
  /// instead of leaving it wherever it naturally falls.
  List<T> _withSelectedFirst(List<T> list) {
    final selected = widget.selectedItem;
    if (selected == null) return list;
    final index = list.indexOf(selected);
    if (index <= 0) return list;
    final reordered = List<T>.of(list);
    reordered.removeAt(index);
    reordered.insert(0, selected);
    return reordered;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final selected = widget.selectedItem != null;
    final bgColor = AppTheme.inputFill(isDark);
    final textColor = isDark ? Colors.white : Colors.black;
    final hintColor = isDark ? Colors.white38 : Colors.black38;
    final popupBg = isDark ? AppTheme.darkPopupSurface : Colors.white;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(),
        const SizedBox(height: 8),
        TypeAheadField<T>(
          controller: _ctrl,
          focusNode: _focusNode,
          suggestionsController: _suggestionsController,

          /// Lets the suggestions box open upward instead of being squeezed
          /// into whatever sliver of room is left below the field once the
          /// keyboard is up.
          autoFlipDirection: true,
          autoFlipMinHeight: 180,
          builder: (ctx, controller, focusNode) {
            /// Badge-branch styling only (see below) — the real search
            /// field's own fill/border live on its `InputDecoration`
            /// instead (the normal pattern, same as every other field in
            /// this app), not on a second, wrapping `Container` decoration.
            /// Stacking both was producing a visible double outline once the
            /// field actually had a focus border to show.
            final fieldDeco = BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
            );

            /// Idle (not focused) with a selection and a badge renderer —
            /// show the value as a badge instead of plain text, matching how
            /// status is displayed everywhere else in the app. Tapping it
            /// hands focus to the real search field below, which then takes
            /// over showing the browsable/searchable list.
            if (!focusNode.hasFocus &&
                selected &&
                widget.selectedBadgeBuilder != null) {
              return GestureDetector(
                onTap: () {
                  /// Requesting focus alone grants focus but doesn't make
                  /// TypeAheadField show its suggestions overlay — that only
                  /// happens in response to interacting with its own
                  /// rendered TextField, which doesn't exist yet while this
                  /// badge is showing. Explicitly opening it (as the clear
                  /// icon below already does) is what actually shows the
                  /// list on this first tap.
                  focusNode.requestFocus();
                  _suggestionsController.open();
                  if (widget.remoteSearch == null) {
                    _suggestionsController.suggestions = _withSelectedFirst(
                      widget.items,
                    );
                  }
                },
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: fieldDeco,
                  child: Row(
                    children: [
                      widget.selectedBadgeBuilder!(widget.selectedItem as T),
                      const Spacer(),
                      GestureDetector(
                        onTap: _clearAndReopen,
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: isDark ? Colors.white38 : Colors.black45,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return TextField(
              controller: controller,
              focusNode: focusNode,
              readOnly: widget.isLoading,
              enabled: !widget.isLoading,
              style: GoogleFonts.manrope(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: textColor,
              ),
              decoration: InputDecoration(
                hintText: widget.isLoading ? 'Loading...' : widget.hintText,
                hintStyle: GoogleFonts.manrope(fontSize: 14, color: hintColor),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),

                /// One border source (here), not a second one on a
                /// wrapping Container — stacking both drew a visible double
                /// outline once this field actually had a focus ring to show.
                filled: true,
                fillColor: bgColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppTheme.primaryColor,
                    width: 2,
                  ),
                ),
                prefixIcon: widget.isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      )
                    : widget.leadingIcon != null
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: widget.leadingIcon,
                      )
                    : null,

                /// A "create new" action replaces the close/chevron
                /// entirely rather than joining it — matching how each
                /// per-screen `commonTypeAhead` version it replaces did
                /// this (a single "+" affordance, no separate clear icon).
                suffixIcon: widget.onCreateNew != null
                    ? IconButton(
                        tooltip: widget.createNewTooltip,
                        icon: const Icon(
                          Icons.add_circle_outline,
                          color: AppTheme.primaryColor,
                        ),
                        onPressed: _handleCreateNew,
                      )
                    : selected
                    ? GestureDetector(
                        onTap: _clearAndReopen,
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: isDark ? Colors.white38 : Colors.black45,
                        ),
                      )
                    : DropdownArrow(isDark: isDark),
              ),
            );
          },
          debounceDuration: const Duration(milliseconds: 300),
          suggestionsCallback: widget.remoteSearch == null
              ? _search
              : _remoteSearch,

          /// Only when paging is on: a list of our own, so it can be told
          /// when it has scrolled to its end and show a spinner row while
          /// the next page loads. Otherwise the package's default list.
          listBuilder:
              widget.remoteSearch != null && widget.remoteSearchMore != null
              ? (ctx, children) => ValueListenableBuilder<bool>(
                  valueListenable: _loadingMore,
                  builder: (_, loadingMore, __) => ListView(
                    controller: _listScroll,
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    reverse:
                        SuggestionsController.of<T>(ctx).effectiveDirection ==
                        VerticalDirection.up,
                    children: [
                      ...children,
                      if (loadingMore)
                        const SizedBox(
                          height: 44,
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              : null,
          itemBuilder: (ctx, item) {
            /// Custom rows (e.g. `MoboDropdownOptionTile`) carry their own
            /// `InkWell`, which wins the tap over TypeAhead's own handler —
            /// so `onSelected` never fired and the list stayed open. Ignoring
            /// the row's pointer events lets TypeAhead handle the tap.
            if (widget.itemBuilder != null) {
              return IgnorePointer(child: widget.itemBuilder!(ctx, item));
            }
            final isSelected =
                widget.selectedItem != null && item == widget.selectedItem;
            return Container(
              color: isSelected
                  ? (isDark
                        ? AppTheme.primaryColor.withValues(alpha: 0.15)
                        : AppTheme.primaryColor.withValues(alpha: 0.08))
                  : Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.displayText(item),
                      style: GoogleFonts.manrope(
                        fontSize: 14,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: isSelected
                            ? AppTheme.primaryColor
                            : (isDark ? Colors.white : Colors.black87),
                      ),
                    ),
                  ),
                  if (isSelected)
                    const Icon(
                      Icons.check_rounded,
                      color: AppTheme.primaryColor,
                      size: 18,
                    ),
                ],
              ),
            );
          },
          onSelected: (item) {
            final text = widget.displayText(item);
            _ctrl.text = text;
            _lastValidText = text;
            widget.onChanged(item);

            /// Unfocus the FIELD, not the scope. FocusNode.unfocus() clears
            /// the focused-children list of its *enclosing* scope, so calling
            /// it on the page's own FocusScopeNode (as
            /// `FocusScope.of(context).unfocus()` does) clears the parent's
            /// list and leaves this page scope still remembering this field
            /// as its focusedChild. Every later modal pop — a picker popup, a
            /// date picker, a dialog — then restores focus here, and because
            /// TypeAheadField defaults to showOnFocus: true, the suggestion
            /// list springs open on its own. Unfocusing the node itself
            /// clears the right list, so there is nothing to restore.
            FocusManager.instance.primaryFocus?.unfocus();
          },
          emptyBuilder: (_) => Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'No data found',
              style: GoogleFonts.manrope(fontSize: 13, color: Colors.grey[500]),
            ),
          ),
          decorationBuilder: (ctx, child) => Material(
            type: MaterialType.card,
            elevation: 6,
            borderRadius: BorderRadius.circular(12),
            color: popupBg,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: child,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLabel() {
    return buildFieldLabel(
      widget.label,
      isRequired: widget.isRequired,
      style: GoogleFonts.manrope(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: widget.isDark ? Colors.white70 : const Color(0xFF7F7F7F),
      ),
    );
  }
}
