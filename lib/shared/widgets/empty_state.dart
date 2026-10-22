import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../core/theme/app_theme.dart';

/// Empty state (CLAUDE.md §2 typography, §5 buttons).
///
/// Title is 18/bold in the primary text colour; subtitle is 14/normal grey.
class EmptyState extends StatelessWidget {
  final String title;
  final String? subtitle;

  /// e.g. assets/lottie/empty_box.json
  final String? lottieAsset;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;
  final double illustrationSize;

  const EmptyState({
    super.key,
    required this.title,
    this.subtitle,
    this.lottieAsset,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.all(24),
    this.illustrationSize = 220,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget fallbackIcon() => Icon(
      icon ?? Icons.inbox_outlined,
      size: illustrationSize * 0.45,
      color: isDark ? Colors.grey[600] : Colors.grey[400],
    );

    final Widget illustration = (lottieAsset != null && lottieAsset!.isNotEmpty)
        ? Lottie.asset(
            lottieAsset!,
            width: illustrationSize,
            height: illustrationSize,
            repeat: true,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stack) => fallbackIcon(),
          )
        : fallbackIcon();

    return Padding(
      padding: padding,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            illustration,
            const SizedBox(height: 12),

            /// §2 — empty-state title.
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF1A1A1A),
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 8),

              /// §2 — empty-state subtitle.
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.normal,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),

              /// §5 — outlined secondary button.
              SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: onAction,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryColor,
                    side: const BorderSide(
                      color: AppTheme.primaryColor,
                      width: 1.5,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  child: Text(
                    actionLabel!,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
