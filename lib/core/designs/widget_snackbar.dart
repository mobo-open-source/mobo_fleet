import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';

/// The tone of a [CustomSnackbar].
enum SnackbarType { info, success, warning, error }

/// Short message shown as an overlay above everything, dialogs included.
class CustomSnackbar {
  static void show({
    required BuildContext context,
    required String title,
    required String message,
    SnackbarType type = SnackbarType.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    _showOverlaySnackbar(context, title, message, type, duration);
  }

  static void _showOverlaySnackbar(
    BuildContext context,
    String title,
    String message,
    SnackbarType type,
    Duration duration,
  ) {
    if (!context.mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = _getColorsForType(type, isDark);
    final navigator = Navigator.of(context, rootNavigator: true);

    /// Closes this message only: another screen may be on top of it by then.
    late final DialogRoute<void> route;
    void close() {
      if (route.isActive) navigator.removeRoute(route);
    }

    route = DialogRoute<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.1),
      builder: (_) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Dismissible(
            key: UniqueKey(),
            direction: DismissDirection.horizontal,
            onDismissed: (_) => close(),
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                margin: const EdgeInsets.only(bottom: 100, left: 16, right: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.backgroundColor,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: colors.iconBackgroundColor,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        colors.icon,
                        size: 16,
                        color: colors.iconColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            message,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.grey[300]
                                  : Colors.grey[100],
                            ),
                          ),
                        ],
                      ),
                    ),

                    GestureDetector(
                      onTap: close,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close,
                          size: 16,
                          color: isDark ? Colors.grey[300] : Colors.grey[100],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    navigator.push(route);
    final timer = Timer(duration, close);
    route.popped.whenComplete(timer.cancel);
  }

  static _SnackbarColors _getColorsForType(SnackbarType type, bool isDark) {
    switch (type) {
      case SnackbarType.info:
        return _SnackbarColors(
          icon: Icons.info_outline,
          iconColor: StatusColors.infoIcon,
          iconBackgroundColor: StatusColors.blue.withValues(alpha: 0.2),
          backgroundColor: isDark
              ? const Color(0xFF2D3748)
              : const Color(0xFF4A5568),
        );
      case SnackbarType.success:
        return _SnackbarColors(
          icon: Icons.check_circle_outline,
          iconColor: StatusColors.successIcon,
          iconBackgroundColor: StatusColors.green.withValues(alpha: 0.2),
          backgroundColor: isDark
              ? const Color(0xFF2D4A3D)
              : const Color(0xFF4A6B5A),
        );
      case SnackbarType.warning:
        return _SnackbarColors(
          icon: Icons.warning_outlined,
          iconColor: StatusColors.warningIcon,
          iconBackgroundColor: StatusColors.orange.withValues(alpha: 0.2),
          backgroundColor: isDark
              ? const Color(0xFF4A3D2D)
              : const Color(0xFF6B5A4A),
        );
      case SnackbarType.error:
        return _SnackbarColors(
          icon: Icons.error_outline,
          iconColor: StatusColors.errorIcon,
          iconBackgroundColor: StatusColors.red.withValues(alpha: 0.2),
          backgroundColor: isDark
              ? const Color(0xFF4A2D2D)
              : const Color(0xFF6B4A4A),
        );
    }
  }

  /// Error snackbar for a failed save: [title] says what failed, [message]
  /// says why. Stays a little longer than the default so it can be read.
  static void showFailure(
    BuildContext context, {
    required String title,
    required String message,
  }) {
    show(
      context: context,
      title: title,
      message: message,
      type: SnackbarType.error,
      duration: const Duration(seconds: 6),
    );
  }

  static void showSuccess(BuildContext context, String message) {
    show(
      context: context,
      title: 'Success',
      message: message,
      type: SnackbarType.success,
    );
  }

  static void showError(BuildContext context, String message) {
    show(
      context: context,
      title: 'Error',
      message: message,
      type: SnackbarType.error,
    );
  }

  static void showInfo(BuildContext context, String message) {
    show(
      context: context,
      title: 'Info',
      message: message,
      type: SnackbarType.info,
    );
  }

  static void showWarning(BuildContext context, String message) {
    show(
      context: context,
      title: 'Warning',
      message: message,
      type: SnackbarType.warning,
    );
  }
}

/// Icon and colours of one [SnackbarType].
class _SnackbarColors {
  final IconData icon;
  final Color iconColor;
  final Color iconBackgroundColor;
  final Color backgroundColor;

  _SnackbarColors({
    required this.icon,
    required this.iconColor,
    required this.iconBackgroundColor,
    required this.backgroundColor,
  });
}
