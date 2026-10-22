import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/theme/app_theme.dart';

/// The app's list search bar.
///
/// Two separate card-like surfaces sitting side by side: the search field,
/// and a square filter button to its right. Both share a 12px corner radius,
/// are borderless at rest and carry the same soft drop shadow. Focus brings
/// up a brand-coloured ring on the field only.
///
/// The filter button is only rendered when [onFilterTap] is supplied — a
/// screen (or tab) with no filter sheet gets a full-width search field
/// instead of a dead button, matching the reference search workflow.
///
/// Typing debounces for 450ms before [onChanged] fires, so a fast typist
/// collapses into a single request instead of one per keystroke; pressing
/// the keyboard's search action bypasses the wait and fires immediately.
class MoboSearchField extends StatefulWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Called after the field is cleared, so the caller can reload its list.
  final VoidCallback? onClear;

  /// When set, the trailing filter button opens the screen's filter sheet.
  /// With no handler the button is omitted entirely.
  final VoidCallback? onFilterTap;

  final bool enabled;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Optional keys for the clear / filter buttons (used by widget tests).
  final Key? clearButtonKey;
  final Key? filterButtonKey;

  const MoboSearchField({
    super.key,
    required this.controller,
    this.hintText = 'Search...',
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.onFilterTap,
    this.clearButtonKey,
    this.filterButtonKey,
    this.enabled = true,
    this.focusNode,
    this.autofocus = false,
  });

  @override
  State<MoboSearchField> createState() => _MoboSearchFieldState();
}

class _MoboSearchFieldState extends State<MoboSearchField> {
  /// Plain nullable field, lazily created — deliberately not `late final`
  /// set from [initState]. Hot reload doesn't re-run `initState` for a
  /// `State` object that already existed before the reload, so a `late`
  /// field left unset by the old `initState` body throws on first access;
  /// a nullable field with a `??=` getter just heals itself instead.
  FocusNode? _internalFocusNode;
  bool _hasFocus = false;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  /// How long to wait after the user stops typing before actually searching.
  /// Firing a request on every keystroke means several requests can be in
  /// flight at once, and a stale one for an earlier, broader query could
  /// resolve after a newer one and silently overwrite it with outdated
  /// results. Waiting for typing to pause collapses a whole word into a
  /// single request.
  static const Duration _debounce = Duration(milliseconds: 450);
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    widget.controller.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    _internalFocusNode?.dispose();
    super.dispose();
  }

  /// Only the clear affordance depends on emptiness, so rebuild on that edge.
  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  void _onFocusChanged() {
    if (mounted) setState(() => _hasFocus = _focusNode.hasFocus);
  }

  void _onFieldChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounce, () => widget.onChanged?.call(value));
  }

  void _onFieldSubmitted(String value) {
    // The keyboard's search/done action means typing is definitely
    // complete — search right away instead of waiting out the debounce.
    _debounceTimer?.cancel();
    widget.onChanged?.call(value);
    widget.onSubmitted?.call(value);
  }

  static const double _height = 48;

  /// Field and button share one corner radius so the two surfaces read as a
  /// matched pair.
  static const double _fieldRadius = 12;
  static const double _buttonRadius = 12;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasFilter = widget.onFilterTap != null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: _buildField(isDark)),
        if (hasFilter) ...[
          const SizedBox(width: 12),
          _buildFilterButton(isDark),
        ],
      ],
    );
  }

  Widget _buildField(bool isDark) {
    final hasText = widget.controller.text.isNotEmpty;
    final Color iconColor = AppTheme.hintColor(isDark);

    /// Shadow lives on this outer, unclipped box — clipping a decoration
    /// also clips its own boxShadow (it paints outside the box's bounds),
    /// which is what made the field lose its definition against the page
    /// background.
    ///
    /// The fill and focus ring live one level in, but deliberately as a bare
    /// `DecoratedBox`, not a second `Container`: giving a `Container` a
    /// `border` makes it auto-pad its child by the border's width
    /// (`BoxDecoration.padding => border.dimensions`), even for a fully
    /// transparent border — which would shift the field's contents by 2px
    /// the moment it takes focus.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_fieldRadius),
        boxShadow: isDark ? const [] : AppShadows.search,
      ),
      child: SizedBox(
        height: _height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isDark ? Colors.grey[850] : Colors.white,
            borderRadius: BorderRadius.circular(_fieldRadius),
            border: Border.all(
              color: _hasFocus ? AppTheme.primaryColor : Colors.transparent,
              width: 2,
            ),
          ),

          /// The icon and the input are laid out by this Row rather than by
          /// `InputDecoration`'s prefixIcon. `InputDecorator` derives its own
          /// content height from the tallest of (prefix, input, suffix) and
          /// then distributes `contentPadding` around that — with a 22px icon
          /// against a ~21px line box the two never share a centre line, which
          /// is what left the glyph and the text both sitting high in the
          /// 48px field. A plain Row with `CrossAxisAlignment.center` centres
          /// each child against the same axis, so they line up exactly.
          child: GestureDetector(
            /// The Row only fills the field's width, not its tap target — so
            /// focus the input when the gaps and the icon are tapped too.
            behavior: HitTestBehavior.opaque,
            onTap: widget.enabled ? _focusNode.requestFocus : null,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(width: 14),
                Icon(Icons.search, size: 22, color: iconColor),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    autofocus: widget.autofocus,
                    enabled: widget.enabled,
                    onChanged: widget.onChanged == null
                        ? null
                        : _onFieldChanged,
                    onSubmitted:
                        widget.onChanged == null && widget.onSubmitted == null
                        ? null
                        : _onFieldSubmitted,
                    textInputAction: TextInputAction.search,
                    cursorColor: AppTheme.primaryColor,

                    /// No `height: 1.0` on either style: forcing the line box
                    /// down to exactly the font size clips the descenders and
                    /// throws the optical centre off. The font's natural line
                    /// height keeps the glyphs centred in their own box.
                    style: TextStyle(
                      color: isDark ? Colors.white : const Color(0xFF1E1E1E),
                      fontWeight: FontWeight.w400,
                      fontSize: 15,
                      letterSpacing: 0,
                    ),
                    decoration: InputDecoration(
                      hintText: widget.hintText,
                      hintStyle: TextStyle(
                        color: AppTheme.hintColor(isDark),
                        fontWeight: FontWeight.w400,
                        fontSize: 15,
                        letterSpacing: 0,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,

                      /// Fully collapsed: the field contributes nothing but its
                      /// own line height, leaving the Row free to centre it.
                      isDense: true,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                if (hasText)
                  IconButton(
                    key: widget.clearButtonKey,
                    icon: Icon(Icons.clear_rounded, color: iconColor, size: 18),
                    tooltip: 'Clear search',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: widget.enabled
                        ? () {
                            _debounceTimer?.cancel();
                            widget.controller.clear();
                            widget.onChanged?.call('');
                            widget.onClear?.call();
                          }
                        : null,
                  ),
                const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterButton(bool isDark) {
    final iconColor = isDark ? Colors.white : const Color(0xFF5F5F5F);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_buttonRadius),
        boxShadow: isDark ? const [] : AppShadows.search,
      ),
      child: Material(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(_buttonRadius),
        child: InkWell(
          key: widget.filterButtonKey,
          onTap: widget.enabled ? widget.onFilterTap : null,
          borderRadius: BorderRadius.circular(_buttonRadius),
          child: SizedBox(
            width: _height,
            height: _height,
            child: Center(
              child: SvgPicture.asset(
                'assets/icons/new_filter.svg',
                width: 18,
                height: 18,
                colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A standalone 40×40 filter button, for a toolbar that keeps the filter
/// action outside the search field.
class MoboFilterIconButton extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;
  final bool hasActiveFilters;

  const MoboFilterIconButton({
    super.key,
    required this.onTap,
    this.icon = Icons.filter_list_rounded,
    this.hasActiveFilters = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: AppShadows.card,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              icon,
              size: 20,
              color: isDark ? Colors.white70 : Colors.grey[700],
            ),
            if (hasActiveFilters)
              Positioned(
                top: 9,
                right: 9,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AppTheme.primaryColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
