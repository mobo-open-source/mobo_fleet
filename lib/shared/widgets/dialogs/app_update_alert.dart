import 'package:flutter/material.dart';
import 'package:upgrader/upgrader.dart';

import '../../../core/theme/app_theme.dart';

/// One Upgrader for the whole app, so the store check runs once per launch.
/// No store link is set: it finds the listing from the package ID / bundle ID.
final Upgrader appUpgrader = Upgrader(
  durationUntilAlertAgain: const Duration(days: 3), // "Maybe Later" = 3 days
);

/// "Update Required" dialog shown over the dashboard when a newer version is
/// on the Play Store / App Store. Needs no backend: it reads the app's own
/// store listing. To force an update, add
/// `[Minimum supported app version: x.y.z]` to the store description — below
/// that version the dialog has no "Maybe Later" and can't be dismissed.
///
/// Always bump the version *name* on release: a build-number-only bump (+N)
/// doesn't trigger the dialog.
class AppUpdateAlert extends UpgradeAlert {
  AppUpdateAlert({super.key, Upgrader? upgrader, super.child})
    : super(
        upgrader: upgrader ?? appUpgrader,
        showIgnore: false, // no "Ignore" button
        barrierDismissible: false, // tapping outside doesn't close it
      );

  @override
  UpgradeAlertState createState() => _AppUpdateAlertState();
}

/// Draws the update dialog in the app's own style.
class _AppUpdateAlertState extends UpgradeAlertState {
  /// Back button can't close a forced update.
  @override
  bool onCanPop() => !widget.upgrader.blocked();

  @override
  Widget alertDialog(
    Key? key,
    String title,
    String message,
    String? releaseNotes,
    BuildContext context,
    bool cupertino,
    UpgraderMessages messages,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    /// True when the installed version is below the store's minimum version.
    final forced = widget.upgrader.blocked();

    return Dialog(
      key: key,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheetTall),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/update_required.gif',
              width: 120,
              height: 120,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 24),
            Text(
              'Update Required',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : AppTheme.dark,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'A new version of Mobo is available with improved performance, '
              'bug fixes and new features.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: AppTheme.secondaryLabelColor(isDark),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                /// Opens the store.
                onPressed: () => onUserUpdated(context, !forced),
                style: ElevatedButton.styleFrom(
                  elevation: 0,
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                ),
                child: const Text(
                  'Update Now',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            if (!forced) ...[
              const SizedBox(height: 12),
              TextButton(
                /// Hides the dialog for 3 days.
                onPressed: () => onUserLater(context, true),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.primaryColor,
                ),
                child: const Text(
                  'Maybe Later',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
