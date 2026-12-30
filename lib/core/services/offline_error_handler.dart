import 'dart:async';
import 'package:flutter/material.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import 'connectivity_service.dart';

/// Tells the user when the connection or the server drops, and when it is back.
class OfflineErrorHandler {
  OfflineErrorHandler._();
  static final OfflineErrorHandler instance = OfflineErrorHandler._();

  StreamSubscription<bool>? _internetSubscription;
  StreamSubscription<bool>? _serverSubscription;
  BuildContext? _lastContext;
  bool _hasShownOfflineSnackbar = false;
  bool _hasShownServerUnreachableSnackbar = false;

  /// Initialize the error handler with connectivity monitoring
  void initialize(BuildContext context) {
    _lastContext = context;
    _startMonitoring();
  }

  /// Update the context (call this when navigating to ensure snackbars show in correct context)
  void updateContext(BuildContext context) {
    _lastContext = context;
  }

  void _startMonitoring() {
    /// Listen to internet connectivity changes
    _internetSubscription?.cancel();
    _internetSubscription = ConnectivityService.instance.onInternetChanged
        .listen((isOnline) {
          if (!isOnline && !_hasShownOfflineSnackbar) {
            _hasShownOfflineSnackbar = true;
            _hasShownServerUnreachableSnackbar = false;
            _showOfflineSnackbar();
          } else if (isOnline && _hasShownOfflineSnackbar) {
            _hasShownOfflineSnackbar = false;
            _showBackOnlineSnackbar();
          }
        });

    /// Listen to server connectivity changes
    _serverSubscription?.cancel();
    _serverSubscription = ConnectivityService.instance.onServerChanged.listen((
      isReachable,
    ) {
      if (!isReachable &&
          !_hasShownServerUnreachableSnackbar &&
          !_hasShownOfflineSnackbar) {
        _hasShownServerUnreachableSnackbar = true;
        _showServerUnreachableSnackbar();
      } else if (isReachable && _hasShownServerUnreachableSnackbar) {
        _hasShownServerUnreachableSnackbar = false;
        _showServerReconnectedSnackbar();
      }
    });
  }

  void _showOfflineSnackbar() {
    if (_lastContext != null && _lastContext!.mounted) {
      CustomSnackbar.showOffline(_lastContext!);
    }
  }

  void _showBackOnlineSnackbar() {
    if (_lastContext != null && _lastContext!.mounted) {
      CustomSnackbar.showInfo(_lastContext!, 'Back online');
    }
  }

  void _showServerUnreachableSnackbar() {
    if (_lastContext != null && _lastContext!.mounted) {
      CustomSnackbar.showServerUnreachable(_lastContext!);
    }
  }

  void _showServerReconnectedSnackbar() {
    if (_lastContext != null && _lastContext!.mounted) {
      CustomSnackbar.showSuccess(_lastContext!, 'Server connection restored');
    }
  }

  /// Dispose subscriptions
  void dispose() {
    _internetSubscription?.cancel();
    _serverSubscription?.cancel();
    _internetSubscription = null;
    _serverSubscription = null;
    _lastContext = null;
  }
}
