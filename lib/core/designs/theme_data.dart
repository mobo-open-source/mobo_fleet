/// Legacy import path for the app theme.
///
/// The palette, shadow and radius tokens now live in
/// `lib/core/theme/app_theme.dart` (CLAUDE.md §0). This file re-exports them so
/// existing `core/designs/theme_data.dart` imports keep resolving to the same
/// `AppTheme` class instead of a second, drifting copy.
library;

export 'package:mobo_projects/core/theme/app_theme.dart';
