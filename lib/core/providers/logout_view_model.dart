import 'package:flutter/material.dart';
import 'package:mobo_projects/features/dashboard/dashboard_provider.dart';

import 'package:mobo_projects/core/providers/clear_provider.dart';
import 'package:provider/provider.dart';
import '../services/session_service.dart';
import '../../features/profile/providers/profile_provider.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../shared/widgets/loaders/loading_widget.dart';
import '../../app_entry.dart';
import '../routing/page_transition.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';

/// Asks for confirmation, then signs the user out.
class LogoutViewModel extends ChangeNotifier {
  Future<void> confirmLogout(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unsentChanges = context.read<ProfileProvider>().hasPendingUpdates;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        elevation: isDark ? 0 : 8,
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        title: Text(
          'Confirm Logout',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: isDark
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
        content: Text(
          'Are you sure you want to log out? Your session will be ended. '
          'Your other saved accounts are removed from this device too.'
          '${unsentChanges ? '\n\nProfile changes that are not sent to Odoo yet will be lost.' : ''}',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: isDark
                ? Colors.grey[300]
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        actionsPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 16,
        ),
        actions: [
          /// The two-button dialog footer convention: an outlined
          /// primary-colour Cancel on the left, a filled primary Log Out on
          /// the right, both height 48 and radius 12, rather than a plain
          /// grey TextButton paired with the Material error colour.
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primaryColor,
                      side: const BorderSide(
                        color: AppTheme.primaryColor,
                        width: 1.5,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Log Out',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await _performLogout(context);
    }
  }

  /// Logs out immediately, with no confirmation — for when the app itself
  /// decides the session can't be used (e.g. the user has no Fleet access).
  Future<void> logoutNow(BuildContext context) => _performLogout(context);

  Future<void> _performLogout(BuildContext context) async {
    /// Taken now: the screen that asked may be gone once Odoo has answered.
    final navigator = Navigator.of(context, rootNavigator: true);
    final sessionService = context.read<SessionService>();
    final dashboardProvider = context.read<DashboardProvider>();
    final clearProviders = ClearProviders.capture(context);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final color = isDark
            ? Colors.white
            : Theme.of(context).colorScheme.primary;
        return PopScope(
          canPop: false,
          child: Dialog(
            backgroundColor: isDark ? Colors.grey[900] : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            elevation: 8,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(16),
                    child: LoadingWidget(
                      size: 50,
                      color: color,
                      variant: LoadingVariant.staggeredDots,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Logging out...',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Please wait while we process your request.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.grey[300] : Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    /// Small delay to let the dialog render smoothly
    await Future.delayed(const Duration(milliseconds: 900));

    await sessionService.logout();
    dashboardProvider.clearDashboard();
    clearProviders();

    /// Navigate to AppEntry (root decides next screen based on session state)
    if (!navigator.mounted) return;
    navigator.pushAndRemoveUntil(
      dynamicRoute(navigator.context, const AppEntry()),
      (route) => false,
    );
    CustomSnackbar.showSuccess(navigator.context, 'Logged out successfully');
  }
}
