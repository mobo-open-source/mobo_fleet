import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../core/designs/custom_designs.dart';
import '../../core/theme/app_theme.dart';

/// The empty state every list screen shows (vehicles, drivers, the four
/// activity tabs): the 200px ghost, a bold title and — when a filter or
/// group-by is active — a "Try adjusting your filters" hint with a
/// **Clear All** button, so the screens can't drift apart.
class ListEmptyState extends StatelessWidget {
  final String title;

  /// A filter or group-by is active: shows the hint and Clear All.
  final bool hasFilters;
  final VoidCallback? onClearAll;

  /// Extra content under the title (e.g. a settings hint).
  final Widget? extra;

  const ListEmptyState({
    super.key,
    required this.title,
    this.hasFilters = false,
    this.onClearAll,
    this.extra,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          height: 220,
          width: 220,
          child: Lottie.asset(
            'assets/lotties/empty ghost.json',
            repeat: true,
            animate: true,
          ),
        ),

        /// A filter, search or group-by that left nothing gets the "No
        /// results" wording and the way out; a plain empty list keeps its
        /// own title.
        Text(
          hasFilters ? 'No results found' : title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : AllDesigns.blackColor,
          ),
        ),
        if (extra != null) ...[const SizedBox(height: 8), extra!],
        if (hasFilters) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Try adjusting your filters or group by',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ),
          if (onClearAll != null) ...[
            const SizedBox(height: 20),
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: onClearAll,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryColor,
                  side: const BorderSide(
                    color: AppTheme.primaryColor,
                    width: 1.5,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                ),
                child: const Text(
                  'Clear All Filters',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ],
      ],
    );

    /// Centred in the space it is given and scrolling, rather than
    /// overflowing, when that space is shorter than the content.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
          ),
          child: Center(child: content),
        ),
      ),
    );
  }
}
