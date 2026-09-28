import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';

import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';

/// The full-width submit button that closes every "add/edit" form
/// (CLAUDE.md §5 — primary button).
///
/// Every form used to inline its own copy of this, and each copy painted the
/// label and icon white no matter what the container behind them was — so on
/// the disabled grey background the label vanished. The disabled foreground
/// belongs to the same decision as the disabled background, so both live here:
/// `grey[300]`/`grey[500]` in light, `grey[700]`/`grey[400]` in dark.
class MoboSubmitButton extends StatelessWidget {
  /// Label shown when the button is idle, e.g. `Add Driver`.
  final String label;

  /// Label shown beside the loading dots, e.g. `Adding...`.
  final String loadingLabel;

  /// A request is in flight: the button stays brand-coloured and ignores taps.
  final bool isLoading;

  /// Whether the form is complete. This drives the *look* only — [onPressed]
  /// still fires so the page can run its own validation and surface which
  /// field is missing, rather than leaving a dead tap.
  final bool isReady;

  final VoidCallback? onPressed;

  /// Leading icon; defaults to the file-add glyph these forms already use.
  final List<List<dynamic>>? icon;

  const MoboSubmitButton({
    super.key,
    required this.label,
    required this.loadingLabel,
    required this.isReady,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    /// Loading keeps the brand fill — the work is under way, so the button is
    /// not "unavailable", it is busy.
    final bool isFilled = isLoading || isReady;

    final Color background = isFilled
        ? AllDesigns.appColor
        : (isDark
              ? AllDesigns.greyShade700Color
              : AllDesigns.greyShade300Color);

    final Color foreground = isFilled
        ? AllDesigns.whiteColor
        : (isDark
              ? AllDesigns.greyShade400Color
              : AllDesigns.greyShade500Color);

    return GestureDetector(
      onTap: isLoading ? null : onPressed,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading) ...[
              LoadingAnimationWidget.staggeredDotsWave(
                color: foreground,
                size: 20,
              ),
              const SizedBox(width: 10),
              Text(
                loadingLabel,
                style: TextStyle(
                  fontSize: 16,
                  color: foreground,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ] else ...[
              HugeIcon(
                icon: icon ?? HugeIcons.strokeRoundedFileAdd,
                color: foreground,
                size: 25,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  color: foreground,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
