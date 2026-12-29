import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../globalkey/global_keys.dart';
import '../providers/clear_provider.dart';
import '../utils/database_expiry.dart';
import 'odoo_session_manager.dart';

/// Foreground-resume backstop for an expired database.
///
/// Odoo only refuses NEW logins once a database is truly expired, so a user
/// already inside the app would otherwise keep working until their next
/// sign-in. Called from the app's lifecycle observer; there is no polling.
///
/// Fails open: a failed check never signs anyone out, and only the current
/// account is ended -- other saved accounts are left alone.
class DatabaseExpiryGuard {
  const DatabaseExpiryGuard._();

  /// Minimum gap between two checks, measured from when the last one
  /// *started*, so rapid pause/resume cycles don't hammer the server.
  static const Duration minInterval = Duration(seconds: 30);

  static bool _running = false;
  static DateTime? _lastCheckStarted;

  @visibleForTesting
  static Future<bool> Function() checkOverride = _defaultCheck;

  @visibleForTesting
  static Future<void> Function() signOutOverride = OdooSessionManager.logout;

  @visibleForTesting
  static Future<bool> Function() isSignedInOverride = _defaultIsSignedIn;

  @visibleForTesting
  static DateTime Function() nowOverride = DateTime.now;

  @visibleForTesting
  static VoidCallback Function() clearLoadedDataOverride = _defaultClear;

  static VoidCallback _defaultClear() {
    final context = navigatorKey.currentContext;
    return context == null ? () {} : ClearProviders.capture(context);
  }

  @visibleForTesting
  static void reset() {
    _running = false;
    _lastCheckStarted = null;
    checkOverride = _defaultCheck;
    signOutOverride = OdooSessionManager.logout;
    isSignedInOverride = _defaultIsSignedIn;
    nowOverride = DateTime.now;
    clearLoadedDataOverride = _defaultClear;
  }

  static Future<bool> _defaultCheck() async {
    final client = await OdooSessionManager.getClientEnsured();
    return DatabaseExpiry.isExpired(client);
  }

  static Future<bool> _defaultIsSignedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('isLoggedIn') ?? false;
  }

  /// Checks the active account's database and, if it has expired, signs the
  /// account out and lands on Server Setup with the reason.
  static Future<void> onAppResumed({bool ignoreRecentCheck = false}) async {
    if (_running) return;
    _running = true;
    try {
      if (!await isSignedInOverride()) return;

      final startedAt = nowOverride();
      final last = _lastCheckStarted;
      if (!ignoreRecentCheck &&
          last != null &&
          startedAt.difference(last) < minInterval) {
        return;
      }
      _lastCheckStarted = startedAt;

      if (!await checkOverride()) {
        /// Not expired -- also make sure the server hasn't revoked the session.
        try {
          final session = await OdooSessionManager.getCurrentSession();
          if (session != null &&
              await OdooSessionManager.isSessionRevoked(
                serverUrl: session.serverUrl,
                sessionId: session.odooSession.id,
              )) {
            await OdooSessionManager.expireSession();
          }
        } catch (_) {
          // Not known to be revoked: the user stays signed in.
        }
        return;
      }

      final clearProviders = clearLoadedDataOverride();
      await signOutOverride();
      clearProviders();
      navigatorKey.currentState?.pushNamedAndRemoveUntil(
        '/server_setup',
        (route) => false,
        arguments: {'initialErrorMessage': DatabaseExpiredException.message},
      );
    } catch (_) {
      /// Fail open: whatever went wrong, the user stays signed in.
    } finally {
      _running = false;
    }
  }
}
