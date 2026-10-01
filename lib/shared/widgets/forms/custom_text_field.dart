import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Standard Mobo form field (CLAUDE.md §6).
///
/// A filled container with a transparent resting border that turns red on
/// error, a label above it, and the error message rendered as a custom `Text`
/// below the field rather than through the built-in `errorText`.
class CustomTextField extends StatefulWidget {
  final TextEditingController controller;
  final String labelText;
  final String? hintText;
  final String? Function(String?)? validator;
  final bool isDark;

  /// Draws a visible resting border (grey) instead of a transparent one.
  final bool showBorder;

  /// §2 — renders the label bold. Plain weight otherwise.
  final bool emphasizeLabel;

  /// Appends the red bold `" *"` required marker to the label (§6).
  final bool isRequired;

  /// Externally supplied error message. Takes precedence over [validator].
  final String? errorText;

  final TextInputType? keyboardType;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final Widget? suffixIcon;
  final Widget? prefixIcon;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final bool readOnly;
  final bool enabled;
  final bool obscureText;
  final TextCapitalization textCapitalization;
  final AutovalidateMode? autovalidateMode;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;

  const CustomTextField({
    required this.controller,
    required this.labelText,
    this.hintText,
    this.validator,
    this.isDark = false,
    this.showBorder = false,
    this.emphasizeLabel = false,
    this.isRequired = false,
    this.errorText,
    this.keyboardType,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.suffixIcon,
    this.prefixIcon,
    this.onChanged,
    this.onTap,
    this.readOnly = false,
    this.enabled = true,
    this.obscureText = false,
    this.textCapitalization = TextCapitalization.none,
    this.autovalidateMode,
    this.focusNode,
    this.textInputAction,
    this.onFieldSubmitted,
    super.key,
  });

  @override
  State<CustomTextField> createState() => _CustomTextFieldState();
}

class _CustomTextFieldState extends State<CustomTextField> {
  String? _validatorError;

  /// Only set (and disposed) when the caller doesn't supply their own
  /// [CustomTextField.focusNode] — this field needs *a* node either way to
  /// know when it's focused, since the wrapping [Container] (not the
  /// [TextFormField] itself, whose own border is disabled) is what actually
  /// draws the focus ring.
  FocusNode? _ownedFocusNode;
  FocusNode get _focusNode => widget.focusNode ?? _ownedFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) _ownedFocusNode = FocusNode();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(CustomTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) {
      (oldWidget.focusNode ?? _ownedFocusNode)?.removeListener(
        _handleFocusChange,
      );
      if (widget.focusNode == null) _ownedFocusNode ??= FocusNode();
      _focusNode.addListener(_handleFocusChange);
    }
  }

  void _handleFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  /// §6 — the visible error message, whichever source it came from.
  String? get _error => widget.errorText ?? _validatorError;

  bool get _hasError => _error != null && _error!.isNotEmpty;

  Color get _borderColor {
    /// An error always wins — a focused-but-invalid field should still read
    /// as invalid, not simply "in progress."
    if (_hasError) return StatusColors.red;
    if (_focusNode.hasFocus) return AppTheme.primaryColor;
    if (widget.showBorder) {
      return widget.isDark ? Colors.grey[700]! : Colors.grey[300]!;
    }
    return Colors.transparent;
  }

  double get _borderWidth => _focusNode.hasFocus && !_hasError ? 2 : 1;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        /// §6 — label above the field, required marker in red bold.
        Text.rich(
          TextSpan(
            text: widget.labelText,
            style: TextStyle(
              fontSize: 16,
              fontWeight: widget.emphasizeLabel
                  ? FontWeight.bold
                  : FontWeight.normal,
              color: AppTheme.labelColor(isDark),
            ),
            children: widget.isRequired
                ? const <InlineSpan>[
                    TextSpan(
                      text: ' *',
                      style: TextStyle(
                        color: StatusColors.red,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ]
                : null,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            color: AppTheme.inputFill(isDark),
            border: Border.all(color: _borderColor, width: _borderWidth),
          ),
          child: TextFormField(
            controller: widget.controller,
            focusNode: _focusNode,
            onChanged: widget.onChanged,
            onTap: widget.onTap,
            readOnly: widget.readOnly,
            enabled: widget.enabled,
            obscureText: widget.obscureText,
            keyboardType: widget.keyboardType ?? TextInputType.text,
            textCapitalization: widget.textCapitalization,
            textInputAction: widget.textInputAction,
            onFieldSubmitted: widget.onFieldSubmitted,
            maxLines: widget.obscureText ? 1 : widget.maxLines,
            minLines: widget.minLines,
            maxLength: widget.maxLength,
            autovalidateMode: widget.autovalidateMode,
            cursorColor: AppTheme.primaryColor,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
            decoration: InputDecoration(
              hintText: widget.hintText,
              prefixIcon: widget.prefixIcon,
              suffixIcon: widget.suffixIcon,
              filled: false,
              counterText: '',
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),

              /// The message is rendered below by hand (§6), so collapse the
              /// built-in slot instead of showing it twice.
              errorStyle: const TextStyle(height: 0, fontSize: 0),
              hintStyle: TextStyle(
                fontWeight: FontWeight.w400,
                fontStyle: FontStyle.italic,
                color: AppTheme.hintColor(isDark),
              ),
            ),
            validator: widget.validator == null
                ? null
                : (value) {
                    final message = widget.validator!(value);
                    if (message != _validatorError) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          setState(() => _validatorError = message);
                        }
                      });
                    }
                    return message;
                  },
          ),
        ),

        /// §6 — custom error text, never the built-in one.
        if (_hasError)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              _error!,
              style: const TextStyle(color: StatusColors.red, fontSize: 12),
            ),
          ),
      ],
    );
  }
}
