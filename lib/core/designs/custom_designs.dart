import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Feature-level colour aliases.
///
/// Every semantic entry delegates to [AppTheme] / [StatusColors] so the app has
/// a single palette (CLAUDE.md §1) — no raw Material colour is introduced here.
/// The neutral `grey*` steps stay on the Material scale because the style guide
/// itself specifies neutrals as `grey[200]`, `grey[850]`, and so on.
class AllDesigns {
  const AllDesigns._();

  /// §1 — Brand
  static const Color appColor = AppTheme.primaryColor;
  static const Color whiteColor = AppTheme.secondaryColor;

  /// §1 — Primary text is #101010, not pure black.
  static const Color blackColor = AppTheme.textPrimary;

  static const Color white = AppTheme.white;

  /// Pale primary tint used behind tag chips (§10).
  static const Color primaryTint = AppTheme.primaryTint;

  /// §1 — Neutrals
  static const Color grey = Colors.grey;
  static final Color grey50 = Colors.grey.shade50;
  static final Color greyShade100Color = Colors.grey.shade100;
  static final Color greyShade300Color = Colors.grey.shade300;
  static final Color greyShade400Color = Colors.grey.shade400;
  static final Color greyShade500Color = Colors.grey.shade500;
  static final Color greyShade600Color = Colors.grey.shade600;
  static final Color greyShade700Color = Colors.grey.shade700;
  static final Color greyShade800Color = Colors.grey.shade800;
  static final Color greyShade900Color = Colors.grey.shade900;

  static const Color divider = AppTheme.divider;

  static const Color black12 = Colors.black12;
  static const Color black26 = Colors.black26;
  static const Color black54 = Colors.black54;

  /// §1 — Status/semantic colours.
  static const Color red = StatusColors.red;
  static const Color red500 = StatusColors.red;
  static final Color red50 = StatusColors.red.withValues(alpha: 0.12);

  static const Color green = StatusColors.green;
  static const Color green600 = StatusColors.green;
  static final Color green50 = StatusColors.green.withValues(alpha: 0.12);

  static const Color blue = StatusColors.blue;
  static final Color blue50 = StatusColors.blue.withValues(alpha: 0.12);

  static const Color orange = StatusColors.orange;
  static final Color orange50 = StatusColors.orange.withValues(alpha: 0.12);

  static const Color teal = StatusColors.teal;

  /// Kept for older call sites; prefer [StatusColors.orange] for "draft".
  static const Color yellow500 = StatusColors.orange;
}

/// Image converter
class AssetImageConvert {
  static const AssetImage loginBgImage = AssetImage("assets/bgImage.png");
  static const AssetImage carImage = AssetImage("assets/fleet_car.png");
  static const AssetImage bikeImage = AssetImage("assets/fleet_bike.png");
  static const AssetImage emptyImage = AssetImage("assets/empty.jpg");
}

/// §2 — App-wide font helper. Manrope is the only UI family the style guide
/// allows, so this is the single place a text style should be built from.
TextStyle moboTextStyle({
  double? fontSize,
  FontWeight fontWeight = FontWeight.normal,
  Color? color,
  double? letterSpacing,
  double? height,
  FontStyle? fontStyle,
}) {
  return GoogleFonts.manrope(
    fontSize: fontSize,
    color: color,
    fontWeight: fontWeight,
    letterSpacing: letterSpacing,
    height: height,
    fontStyle: fontStyle,
  );
}

/// Shell tab indexes — the order of `BottomNavigationBarPage.screens`.
/// Named so a jump between tabs reads as a destination rather than a number.
class FleetTabs {
  static const int dashboard = 0;
  static const int vehicles = 1;
  static const int drivers = 2;
  static const int activity = 3;
}

/// Activity tabs index
class ActivityTabs {
  static const int fuel = 0;
  static const int odometer = 1;
  static const int service = 2;
  static const int contract = 3;
}
