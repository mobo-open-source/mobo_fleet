import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Mobo design tokens and app themes.
///
/// Single source of truth for the palette, typography,
/// shadows and the radius scale. Never hard-code a raw Material
/// colour in a widget — reach for a token here or in [StatusColors].
class AppTheme {
  const AppTheme._();

  /// Brand
  static const Color primaryColor = Color(0xFFC03355);
  static const Color secondaryColor = Color(0xFFFFFFFF);

  /// Neutrals
  static const Color dark = Color(0xFF101010);
  static const Color white = Color(0xFFFFFFFF);
  static const Color lightGrey = Color(0xFFF3F3F3);
  static const Color background = lightGrey;
  static const Color scaffoldBackground = Color(0xFFFAFAFA);
  static const Color textPrimary = Color(0xFF101010);
  static const Color textSecondary = Color(0xFF666666);
  static const Color divider = Color(0xFFE0E0E0);

  /// Reference shadow colour constant — black @ ~10%.
  static const Color shadow = Color(0x1A000000);

  /// Dark theme surfaces
  static const Color darkScaffoldBackground = Color(0xFF212121);
  static const Color darkSurface = Color(0xFF1E1E1E);
  static const Color darkPopupSurface = Color(0xFF2C2C2C);

  /// Filled input surface (light). Dark uses [inputFillDark].
  static const Color inputFillLight = Color(0xFFF2F4F6);
  static const Color inputFillDark = Color(0xFF2C2C2C);

  /// Popup search box fill (light).
  static const Color popupSearchFillLight = Color(0xFFF3F4F6);

  /// Pale primary tint behind tag chips and multi-select chips.
  static const Color primaryTint = Color(0xFFFCE7EE);

  /// Gold used by the star rating control. Named here rather than reaching for
  /// `Colors.amber` in a widget.
  static const Color ratingStar = Color(0xFFFFC107);

  /// Search field surface (dark). Light is plain white.
  static const Color searchFillDark = Color(0xFF2A2A2A);

  /// Convenience surface/fill helpers so widgets don't re-derive them.
  static Color surface(bool isDark) => isDark ? Colors.grey[850]! : white;
  static Color inputFill(bool isDark) =>
      isDark ? inputFillDark : inputFillLight;
  static Color cardBorder(bool isDark) =>
      isDark ? Colors.grey[850]! : Colors.grey[200]!;
  static Color labelColor(bool isDark) => isDark ? Colors.white : dark;
  static Color secondaryLabelColor(bool isDark) =>
      isDark ? Colors.grey[400]! : Colors.grey[600]!;
  static Color hintColor(bool isDark) =>
      isDark ? Colors.grey[400]! : Colors.grey[600]!;
  static Color subtitleColor(bool isDark) =>
      isDark ? Colors.white60 : Colors.black54;
  static Color valueColor(bool isDark) => isDark ? Colors.white : dark;

  /// Form-field typography, matching the Sales app's fields.
  ///
  /// Both sizes are stated explicitly rather than inherited: a `TextField`
  /// with no `style` falls back to the ambient text theme, which differs by
  /// context and left the same field looking different from screen to screen.
  ///
  /// The hint is the same size as the value it stands in for, so the field
  /// does not appear to resize as soon as it is filled in — only the weight
  /// changes (w400 → w600).
  static TextStyle fieldValueStyle(bool isDark) => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: isDark ? Colors.white : dark,
  );

  static TextStyle fieldHintStyle(bool isDark) => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: isDark ? Colors.white54 : Colors.grey[600],
  );

  /// The grey label that sits above a field.
  static TextStyle fieldLabelStyle(bool isDark) => TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: isDark ? Colors.white70 : const Color(0xFF7F7F7F),
  );

  /// Manrope app-wide, with each role's size/weight explicitly stated.
  ///
  /// Previously this merged Manrope onto an empty `const TextTheme()`, which
  /// left every role's `fontSize`/`fontWeight` null — so any widget reading
  /// `Theme.of(context).textTheme.titleMedium` (etc.) directly, rather than
  /// through one of this file's own `buildText`-style helpers, rendered at
  /// whatever the ambient `DefaultTextStyle` happened to fall back to, not a
  /// deliberate size. Stating every value here is what makes that ambient
  /// lookup actually mean something.
  static TextTheme _buildTextTheme(Color bodyColor, Color mutedColor) {
    final f = GoogleFonts.manrope().fontFamily;
    return TextTheme(
      displayLarge: TextStyle(
        fontFamily: f,
        fontSize: 32,
        fontWeight: FontWeight.w800,
        color: bodyColor,
      ),
      displayMedium: TextStyle(
        fontFamily: f,
        fontSize: 28,
        fontWeight: FontWeight.w800,
        color: bodyColor,
      ),
      headlineLarge: TextStyle(
        fontFamily: f,
        fontSize: 25,
        fontWeight: FontWeight.w700,
        color: bodyColor,
      ),
      headlineMedium: TextStyle(
        fontFamily: f,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: bodyColor,
      ),
      headlineSmall: TextStyle(
        fontFamily: f,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: bodyColor,
      ),
      titleLarge: TextStyle(
        fontFamily: f,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: bodyColor,
      ),
      titleMedium: TextStyle(
        fontFamily: f,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: bodyColor,
      ),
      titleSmall: TextStyle(
        fontFamily: f,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: bodyColor,
      ),
      bodyLarge: TextStyle(
        fontFamily: f,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: bodyColor,
      ),
      bodyMedium: TextStyle(
        fontFamily: f,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: bodyColor,
      ),
      bodySmall: TextStyle(
        fontFamily: f,
        fontSize: 13,
        fontWeight: FontWeight.w400,
        color: mutedColor,
      ),
      labelLarge: TextStyle(
        fontFamily: f,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: bodyColor,
      ),
      labelMedium: TextStyle(
        fontFamily: f,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: mutedColor,
      ),
      labelSmall: TextStyle(
        fontFamily: f,
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: mutedColor,
      ),
    );
  }

  /// Buttons are flat; depth only ever comes from an explicit BoxShadow.
  ///
  /// Note the height budget this creates: a `SizedBox(height: 48)` wrapper
  /// plus vertical 12 padding leaves 24px for the child, hence
  /// the 24px loader in buttons.
  static ElevatedButtonThemeData _elevatedButtonTheme() {
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        shadowColor: Colors.transparent,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,

        /// Vertical 12; horizontal 16 keeps Flutter's default side
        /// padding for buttons that size to their content — a bare
        /// `symmetric(vertical: 12)` here would zero it app-wide.
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
    );
  }

  static OutlinedButtonThemeData _outlinedButtonTheme() {
    return OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: primaryColor,
        side: const BorderSide(color: primaryColor, width: 1.5),

        /// Vertical 12; horizontal 16 keeps Flutter's default side
        /// padding for buttons that size to their content — a bare
        /// `symmetric(vertical: 12)` here would zero it app-wide.
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
    );
  }

  /// Filled input with a transparent resting border.
  static InputDecorationTheme _inputDecorationTheme(bool isDark) {
    return InputDecorationTheme(
      filled: true,
      fillColor: isDark ? inputFillDark : inputFillLight,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      hintStyle: TextStyle(
        fontWeight: FontWeight.w400,
        color: hintColor(isDark),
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
        borderSide: const BorderSide(color: primaryColor, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: StatusColors.red, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: StatusColors.red, width: 2),
      ),
    );
  }

  /// Dialogs are fully rounded at 20, flat.
  static DialogThemeData _dialogTheme(bool isDark) {
    return DialogThemeData(
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      backgroundColor: isDark ? darkSurface : white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
    );
  }

  /// Bottom sheets are top-rounded only.
  static BottomSheetThemeData _bottomSheetTheme(bool isDark) {
    return BottomSheetThemeData(
      elevation: 0,
      backgroundColor: isDark ? darkSurface : Colors.grey[50],
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
    );
  }

  /// Checkboxes are square (radius 4) with a primary fill when checked
  /// and a 1.5px primary border when unchecked — never the native round one.
  static CheckboxThemeData _checkboxTheme(bool isDark) {
    return CheckboxThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return BorderSide(
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
            width: 1.5,
          );
        }
        return const BorderSide(color: primaryColor, width: 1.5);
      }),
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (!states.contains(WidgetState.selected)) return Colors.transparent;
        if (states.contains(WidgetState.disabled)) {
          return isDark ? Colors.grey[700]! : Colors.grey[300]!;
        }
        return primaryColor;
      }),
      checkColor: const WidgetStatePropertyAll<Color>(Colors.white),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  /// Row-action popup menus.
  static PopupMenuThemeData _popupMenuTheme(bool isDark) {
    return PopupMenuThemeData(
      color: isDark ? darkPopupSurface : white,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    );
  }

  static ThemeData lightTheme = ThemeData(
    brightness: Brightness.light,
    primaryColor: primaryColor,
    fontFamily: GoogleFonts.manrope().fontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: Brightness.light,
      primary: primaryColor,
      secondary: secondaryColor,
    ),
    scaffoldBackgroundColor: scaffoldBackground,
    dividerColor: divider,
    appBarTheme: const AppBarTheme(
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      elevation: 0,
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
    ),
    elevatedButtonTheme: _elevatedButtonTheme(),
    outlinedButtonTheme: _outlinedButtonTheme(),
    inputDecorationTheme: _inputDecorationTheme(false),
    dialogTheme: _dialogTheme(false),
    bottomSheetTheme: _bottomSheetTheme(false),
    popupMenuTheme: _popupMenuTheme(false),
    checkboxTheme: _checkboxTheme(false),
    primaryTextTheme: _buildTextTheme(dark, textSecondary),
    textTheme: _buildTextTheme(dark, textSecondary),
  );

  static ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    primaryColor: primaryColor,
    fontFamily: GoogleFonts.manrope().fontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: Brightness.dark,
      primary: primaryColor,
      secondary: secondaryColor,
    ),
    scaffoldBackgroundColor: darkScaffoldBackground,
    appBarTheme: const AppBarTheme(
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      elevation: 0,
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
    ),
    elevatedButtonTheme: _elevatedButtonTheme(),
    outlinedButtonTheme: _outlinedButtonTheme(),
    inputDecorationTheme: _inputDecorationTheme(true),
    dialogTheme: _dialogTheme(true),
    bottomSheetTheme: _bottomSheetTheme(true),
    popupMenuTheme: _popupMenuTheme(true),
    checkboxTheme: _checkboxTheme(true),

    /// Fieldservice's `textDarkSub`; fleet has no named token for this
    /// dark-mode muted-text shade, so it's stated literally here.
    primaryTextTheme: _buildTextTheme(Colors.white, const Color(0xFF9CA3AF)),
    textTheme: _buildTextTheme(Colors.white, const Color(0xFF9CA3AF)),
  );
}

/// The radius scale. Default to [AppRadius.md] when unsure.
class AppRadius {
  const AppRadius._();

  /// Small chip corner, tiny inner accents.
  static const double xs = 4;

  /// Compact/status dropdown, icon-button container.
  static const double compact = 5;

  /// Small tab/segment chip.
  static const double segment = 6;

  /// Dropdown/filter control, popup menus.
  static const double sm = 8;

  /// Segmented view-selector, quantity/numeric field.
  static const double numeric = 10;

  /// Default — cards, list tiles, buttons, text fields, tag chips.
  static const double md = 12;

  /// Kanban column, bottom sheet top, panel/section container.
  static const double lg = 16;

  /// Canonical status badge.
  static const double badge = 18;

  /// Pill buttons/chips, dialogs, pagination counter pill.
  static const double pill = 20;

  /// Tall/full bottom sheet variant (rare).
  static const double sheetTall = 28;
}

/// Depth comes only from these explicit shadows, never from Material
/// `elevation`.
class AppShadows {
  const AppShadows._();

  /// Standard "flat card" shadow — list items, list-style cards, form cards.
  static const BoxShadow cardShadow = BoxShadow(
    color: Color(0x0D000000),
    offset: Offset(0, 6),
    blurRadius: 16,
    spreadRadius: 2,
  );

  /// "Panel" shadow — bigger surfaces like chart containers, dashboard
  /// sections.
  static BoxShadow panelShadow(bool isDark) => BoxShadow(
    color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.08),
    blurRadius: 12,
    offset: const Offset(0, 4),
  );

  /// Soft shadow for pill-shaped search bars only.
  static const BoxShadow searchShadow = BoxShadow(
    color: Color(0x0A000000),
    offset: Offset(3, 11),
    blurRadius: 8.5,
    spreadRadius: -3,
  );

  /// Faded, diffused shadow for the vehicle and driver lists: a wide, very
  /// light ambient layer plus a tight contact layer, so the card lifts off the
  /// page gently instead of reading as a hard edge. Still no spread, and never
  /// on buttons.
  static List<BoxShadow> soft(bool isDark) => <BoxShadow>[
    BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
      offset: const Offset(0, 10),
      blurRadius: 28,
      spreadRadius: -4,
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.04),
      offset: const Offset(0, 2),
      blurRadius: 8,
    ),
  ];

  static const List<BoxShadow> card = <BoxShadow>[cardShadow];
  static const List<BoxShadow> search = <BoxShadow>[searchShadow];
  static List<BoxShadow> panel(bool isDark) => <BoxShadow>[panelShadow(isDark)];
}

/// Status/semantic colours. Use these for every status or stage
/// indicator instead of inventing new ones.
class StatusColors {
  const StatusColors._();

  /// approved, done, posted, won, paid, planned
  static const Color green = Color(0xFF00A63E);

  /// sent, qualified, in-progress/proposal
  static const Color blue = Color(0xFF3B82F6);

  /// draft
  static const Color orange = Color(0xFFF97316);

  /// cancelled, lost
  static const Color red = Color(0xFFEF4444);

  /// locked/done (secondary "complete" state)
  static const Color teal = Color(0xFF14B8A6);

  /// unknown/default fallback
  static const Color grey = Color(0xFF6B7280);

  /// Info tint pair.
  static const Color infoIcon = Color(0xFF90CAF9);
  static Color get infoIconBackground => blue.withValues(alpha: 0.2);
  static const Color infoBackgroundDark = Color(0xFF2D3748);
  static const Color infoBackgroundLight = Color(0xFF4A5568);

  /// Success tint pair.
  static const Color successIcon = Color(0xFF81C784);
  static Color get successIconBackground => green.withValues(alpha: 0.2);
  static const Color successBackgroundDark = Color(0xFF2D4A3D);
  static const Color successBackgroundLight = Color(0xFF4A6B5A);

  /// Warning tint pair.
  static const Color warningIcon = Color(0xFFFFB74D);
  static Color get warningIconBackground => orange.withValues(alpha: 0.2);
  static const Color warningBackgroundDark = Color(0xFF4A3D2D);
  static const Color warningBackgroundLight = Color(0xFF6B5A4A);

  /// Error tint pair.
  static const Color errorIcon = Color(0xFFE57373);
  static Color get errorIconBackground => red.withValues(alpha: 0.2);
  static const Color errorBackgroundDark = Color(0xFF4A2D2D);
  static const Color errorBackgroundLight = Color(0xFF6B4A4A);

  /// Maps an Odoo-style state key onto its semantic colour.
  static Color colorFor(String? state) {
    switch ((state ?? '').toLowerCase().trim()) {
      case 'approved':
      case 'done':
      case 'posted':
      case 'won':
      case 'paid':
      case 'planned':
      case 'active':
      case 'open':
      case 'sale':
      case 'purchase':
        return green;
      case 'sent':
      case 'qualified':
      case 'proposal':
      case 'in_progress':
      case 'in progress':
      case 'progress':
      case 'assigned':
      case 'confirmed':
        return blue;
      case 'draft':
      case 'new':
      case 'to_do':
      case 'todo':
      case 'waiting':
        return orange;
      case 'cancel':
      case 'cancelled':
      case 'canceled':
      case 'lost':
      case 'expired':
      case 'refused':
        return red;
      case 'locked':
      case 'closed':
        return teal;
      default:
        return grey;
    }
  }

  /// Humanises an Odoo state key for display in a badge.
  static String labelFor(String? state) {
    final raw = (state ?? '').trim();
    if (raw.isEmpty) return 'Unknown';
    switch (raw.toLowerCase()) {
      case 'cancel':
        return 'Cancelled';
      case 'in_progress':
        return 'In Progress';
      case 'to_do':
      case 'todo':
        return 'To Do';
      case 'sale':
        return 'Sale Order';
      default:
        final words = raw.replaceAll('_', ' ').split(' ');
        return words
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
    }
  }

  /// The canonical status badge. No border; the tint carries the state.
  static Widget buildStatusBadge(
    String? state, {
    bool isDark = false,
    String? label,
    Color? color,
  }) {
    final Color statusColor = color ?? colorFor(state);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.15)
            : statusColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.badge),
      ),
      child: Text(
        label ?? labelFor(state),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : statusColor,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}
