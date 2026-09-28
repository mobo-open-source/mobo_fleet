import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Legacy loose colour constants.
///
/// Kept for older call sites only — these now delegate to [AppTheme] so the
/// palette has a single source of truth (CLAUDE.md §0/§1). Prefer
/// `AppTheme.*` / `StatusColors.*` in new code.
@Deprecated('Use AppTheme.primaryColor instead.')
const Color primaryColor = AppTheme.primaryColor;

@Deprecated('Use AppTheme.secondaryColor instead.')
const Color secondaryColor = AppTheme.secondaryColor;

@Deprecated('Use AppTheme.white instead.')
const Color whiteColor = AppTheme.white;

@Deprecated('Use AppTheme.background instead.')
const Color backgroundColor = AppTheme.background;

@Deprecated('Use AppTheme.textPrimary instead.')
const Color blackColor = AppTheme.textPrimary;
