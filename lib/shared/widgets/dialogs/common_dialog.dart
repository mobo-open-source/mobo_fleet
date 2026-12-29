import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/theme/app_theme.dart';

/// Common, theme-aware popup dialog used across the app
/// Supports: title, description, optional input field, 1-2 action buttons, and optional leading icon.
class CommonDialog extends StatelessWidget {
  final String title;
  final String? message;
  final List<List<dynamic>>? icon;
  final bool showInput;
  final String? inputHint;
  final TextEditingController? controller;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool destructivePrimary;

  /// When true, renders the icon at the top center with centered title/message
  /// to match the app's confirmation/discard dialog design.
  final bool topIconCentered;

  /// Optional custom body placed between the header and action buttons
  final Widget? body;

  const CommonDialog({
    super.key,
    required this.title,
    this.message,
    this.icon,
    this.showInput = false,
    this.inputHint,
    this.controller,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.destructivePrimary = false,
    this.topIconCentered = false,
    this.body,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.primaryColor;

    final primaryBg = primary;
    final primaryFg = Colors.white;

    /// Dialogs are fully rounded at 20 and flat.
    return Dialog(
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      backgroundColor: isDark ? AppTheme.darkSurface : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (topIconCentered) ...[
              if (icon != null) ...[
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: HugeIcon(
                      icon: icon ?? [],
                      size: 26,
                      color: destructivePrimary ? StatusColors.red : primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              if (message != null && message!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: isDark ? Colors.grey[300] : Colors.grey[700],
                  ),
                ),
              ],
            ] else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (destructivePrimary ? StatusColors.red : primary)
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color:
                              (destructivePrimary ? StatusColors.red : primary)
                                  .withValues(alpha: 0.2),
                        ),
                      ),
                      child: HugeIcon(
                        icon: icon ?? [],
                        size: 20,
                        color: destructivePrimary ? StatusColors.red : primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
              if (message != null && message!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: isDark ? Colors.grey[300] : Colors.grey[700],
                  ),
                ),
              ],
            ],
            if (body != null) ...[const SizedBox(height: 12), body!],
            if (showInput) ...[
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                cursorColor: primary,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),

                /// Filled surface, transparent resting border.
                decoration: InputDecoration(
                  hintText: inputHint ?? 'Placeholder',
                  hintStyle: TextStyle(
                    fontWeight: FontWeight.w400,
                    fontStyle: FontStyle.italic,
                    color: AppTheme.hintColor(isDark),
                  ),
                  filled: true,
                  fillColor: AppTheme.inputFill(isDark),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: BorderSide(color: primary, width: 2),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),

            /// Two-button footer: outlined left, filled right, both 48 high.
            Row(
              children: [
                if (secondaryLabel != null && onSecondary != null) ...[
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: onSecondary,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(
                            color: AppTheme.primaryColor,
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                        child: Text(
                          secondaryLabel!,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: onPrimary,
                      style: ElevatedButton.styleFrom(
                        /// Matches the reference app's discard dialog: a
                        /// destructive action only tints the icon badge red
                        /// (above) — the primary button itself stays the
                        /// ordinary brand colour rather than turning red too.
                        backgroundColor: primaryBg,
                        foregroundColor: primaryFg,
                        elevation: 0,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                      ),
                      child: Text(
                        primaryLabel,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Helpers
  static Future<bool?> confirm(
    BuildContext context, {
    required String title,
    String? message,
    String confirmText = 'Confirm',
    String cancelText = 'Cancel',
    bool destructive = false,
    List<List<dynamic>>? icon,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => CommonDialog(
        title: title,
        message: message,
        icon: icon,
        primaryLabel: confirmText,
        onPrimary: () => Navigator.of(ctx).pop(true),
        secondaryLabel: cancelText,
        onSecondary: () => Navigator.of(ctx).pop(false),
        destructivePrimary: destructive,
      ),
    );
  }

  /// Single-button notice — an outcome the user can only acknowledge, with
  /// no choice to make, so it deliberately has no Cancel.
  ///
  /// `barrierDismissible` is off: the message is the whole point of the
  /// dialog, and a stray tap outside it shouldn't dismiss something the user
  /// may not have read yet.
  static Future<void> alert(
    BuildContext context, {
    required String title,
    String? message,
    String confirmText = 'OK',
    List<List<dynamic>>? icon,
    bool destructive = false,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => CommonDialog(
        title: title,
        message: message,
        icon: icon,
        primaryLabel: confirmText,
        onPrimary: () => Navigator.of(ctx).pop(),
        destructivePrimary: destructive,
      ),
    );
  }

  static Future<String?> prompt(
    BuildContext context, {
    required String title,
    String? message,
    String placeholder = 'Enter value',
    String confirmText = 'Confirm',
    String cancelText = 'Cancel',
    List<List<dynamic>>? icon,
  }) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => CommonDialog(
        title: title,
        message: message,
        icon: icon,
        showInput: true,
        controller: controller,
        inputHint: placeholder,
        primaryLabel: confirmText,
        onPrimary: () => Navigator.of(ctx).pop(controller.text.trim()),
        secondaryLabel: cancelText,
        onSecondary: () => Navigator.of(ctx).pop(null),
      ),
    );
  }
}
