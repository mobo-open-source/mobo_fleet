import 'package:flutter/material.dart';

/// Central place for every "does this need to look different on a bigger
/// screen / sideways / on a small phone" decision.
///
/// Before this existed, exactly three files (`profile_screen.dart`,
/// `profile_detail_screen.dart`, `profile_header_card.dart`) each declared
/// their own private, near-identical `double rs(double size) { ... }`
/// closure, and every other page had no width awareness at all — a 768px+
/// tablet or a landscape phone rendered pixel-for-pixel the same layout as
/// a 375px portrait phone, just stretched. Text-level scaling is instead
/// applied once, globally, via the `MediaQuery.textScaler` override in
/// `main.dart` (`MyApp.build`'s `MaterialApp.builder`), so every `Text`
/// widget in the app scales with device width automatically. What's left
/// here is layout-level: grid column counts, and capping how wide page
/// content is allowed to stretch on a tablet or in landscape.
class ResponsiveUtils {
  const ResponsiveUtils._();

  /// Below this, a device counts as a "big screen" (tablet, foldable
  /// unfolded, ...) regardless of orientation. Uses `shortestSide` rather
  /// than `width` so a phone in landscape (wide but not truly a tablet)
  /// isn't misclassified — a 900×420 phone has a 420 shortest side, well
  /// under this, while a 768×1024 tablet has a 768 shortest side either way
  /// up.
  static const double _tabletShortestSide = 600;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= _tabletShortestSide;

  static bool isLandscape(BuildContext context) =>
      MediaQuery.orientationOf(context) == Orientation.landscape;

  /// Kept so existing call sites keep compiling. Page content now always
  /// stretches the full screen width (tablets/iPads included).
  static const double maxContentWidth = double.infinity;

  /// Passthrough: pages fill the full width on every device, so no centering
  /// or max-width cap is applied.
  static Widget constrainedContent(BuildContext context, Widget child) => child;

  /// How many columns a stat/card grid should use at the current width.
  /// Phone portrait keeps whatever the caller already designed for
  /// (2, matching every existing dashboard grid); a wider screen gets more
  /// columns so cards stay a reasonable size instead of stretching.
  static int gridColumns(
    BuildContext context, {
    int phonePortrait = 2,
    int phoneLandscape = 3,
    int tablet = 3,
    int tabletLandscape = 4,
  }) {
    final tabletSized = isTablet(context);
    final landscape = isLandscape(context);
    if (tabletSized) return landscape ? tabletLandscape : tablet;
    return landscape ? phoneLandscape : phonePortrait;
  }

  /// Caps a width that was designed as a fraction of the screen (e.g. a
  /// horizontally-scrolling stat card sized `screenWidth * 0.7`) so it
  /// doesn't balloon into an oversized card on a tablet or landscape phone,
  /// where that same fraction is a much larger absolute number than the
  /// phone-portrait case it was tuned for.
  static double cappedFractionalWidth(
    BuildContext context,
    double fraction, {
    double maxWidth = 280,
  }) {
    final width = MediaQuery.sizeOf(context).width * fraction;
    return width > maxWidth ? maxWidth : width;
  }
}
