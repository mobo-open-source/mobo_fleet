import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

enum ShimmerType {
  standard,
  simple,
  product,
  search,
  settings,
  profile,
  form,
}

/// A shimmer text-line placeholder sized as a fraction of the space its
/// parent actually gives it, rather than a fixed pixel value.
///
/// A literal `width: 220` reads fine on the phone it was eyeballed against,
/// but overflows a narrower device (the fixed width doesn't shrink with its
/// container) and looks sparse and arbitrary on a wider one (it doesn't
/// grow either). Since every call site here already lives inside an
/// `Expanded`/`Column` with a bounded width, scaling by that available
/// width — via [FractionallySizedBox] — keeps the same short/medium/long
/// visual proportions on every screen size instead of one fixed guess.
class _ShimmerLine extends StatelessWidget {
  final double height;
  final double widthFactor;
  final Color color;
  final double borderRadius;

  const _ShimmerLine({
    required this.height,
    required this.color,
    this.widthFactor = 1.0,
    this.borderRadius = 4,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: widthFactor.clamp(0.0, 1.0),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(borderRadius),
          ),
        ),
      ),
    );
  }
}

class ListShimmer {
  /// Build standard list item shimmer (for customers, contacts, etc.)
  static Widget buildListItemShimmer(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final highlight = isDark ? Colors.grey[700]! : Colors.grey[100]!;
    final cardBg = isDark ? Colors.grey[850]! : Colors.white;

    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withOpacity(0.3)
                  : Colors.black.withOpacity(0.05),
              blurRadius: 4,
              spreadRadius: 1,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            /// Avatar/Icon shimmer
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: base,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 16),
            /// Content shimmer
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ShimmerLine(height: 18, color: base),
                  const SizedBox(height: 10),
                  _ShimmerLine(height: 16, widthFactor: 0.75, color: base),
                  const SizedBox(height: 8),
                  _ShimmerLine(height: 14, widthFactor: 0.5, color: base),
                ],
              ),
            ),
            const SizedBox(width: 16),
            /// Status/Amount shimmer — short, badge-sized content that
            /// doesn't grow with screen width in the real UI either, so a
            /// fixed size here matches the real component rather than
            /// fighting it.
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: 70,
                  height: 24,
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 90,
                  height: 18,
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Build simple list item shimmer (compact version)
  static Widget buildSimpleListItemShimmer(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final highlight = isDark ? Colors.grey[700]! : Colors.grey[100]!;
    final cardBg = isDark ? Colors.grey[850]! : Colors.white;

    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ShimmerLine(height: 16, color: base),
                  const SizedBox(height: 8),
                  _ShimmerLine(height: 14, widthFactor: 0.6, color: base),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Build product list item shimmer
  static Widget buildProductListItemShimmer(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final highlight = isDark ? Colors.grey[700]! : Colors.grey[100]!;
    final cardBg = isDark ? Colors.grey[850]! : Colors.white;

    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: base,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ShimmerLine(height: 18, color: base),
                  const SizedBox(height: 10),
                  _ShimmerLine(height: 16, widthFactor: 0.6, color: base),
                  const SizedBox(height: 8),
                  _ShimmerLine(height: 14, widthFactor: 0.4, color: base),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: 80,
                  height: 18,
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 60,
                  height: 16,
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Build list shimmer with multiple items
  static Widget buildListShimmer(
    BuildContext context, {
    int itemCount = 8,
    ShimmerType type = ShimmerType.standard,
  }) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        switch (type) {
          case ShimmerType.product:
            return buildProductListItemShimmer(context);
          case ShimmerType.simple:
            return buildSimpleListItemShimmer(context);
          case ShimmerType.profile:
            return buildProfileFormShimmer(context);
          case ShimmerType.standard:
          default:
            return buildListItemShimmer(context);
        }
      },
    );
  }

  /// Build profile-form shimmer — a centered avatar followed by stacked
  /// full-width field placeholders, matching `ProfileDetailScreen`'s own
  /// layout instead of the row-style list item every other type renders.
  static Widget buildProfileFormShimmer(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final highlight = isDark ? Colors.grey[700]! : Colors.grey[100]!;
    final fieldFill = isDark ? const Color(0xFF2A2A2A) : const Color(0xffF8FAFB);

    Widget field() => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Container(
            height: 72,
            decoration: BoxDecoration(
              color: fieldFill,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );

    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: base,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(height: 32),
            _ShimmerLine(height: 18, widthFactor: 0.45, color: base),
            const SizedBox(height: 20),
            field(),
            field(),
            field(),
            field(),
            field(),
            field(),
          ],
        ),
      ),
    );
  }

  /// Build grouped list shimmer (for group by views)
  static Widget buildGroupedListShimmer(
    BuildContext context, {
    int groupCount = 3,
    int itemsPerGroup = 3,
    ShimmerType type = ShimmerType.standard,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final highlight = isDark ? Colors.grey[700]! : Colors.grey[100]!;

    return Column(
      children: List.generate(groupCount, (groupIndex) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            /// Group header shimmer
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Shimmer.fromColors(
                baseColor: base,
                highlightColor: highlight,
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: base,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 150,
                      height: 18,
                      decoration: BoxDecoration(
                        color: base,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 30,
                      height: 16,
                      decoration: BoxDecoration(
                        color: base,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            /// Group items shimmer
            ...List.generate(itemsPerGroup, (itemIndex) {
              switch (type) {
                case ShimmerType.product:
                  return buildProductListItemShimmer(context);
                case ShimmerType.simple:
                  return buildSimpleListItemShimmer(context);
                case ShimmerType.standard:
                default:
                  return buildListItemShimmer(context);
              }
            }),
            const SizedBox(height: 16),
          ],
        );
      }),
    );
  }
}
