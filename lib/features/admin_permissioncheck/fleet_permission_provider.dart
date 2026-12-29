import 'package:flutter/foundation.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';

/// Whether the user belongs to Odoo's fleet user or fleet manager group.
class FleetPermissionProvider extends ChangeNotifier {
  bool isCheckingg = false;
  bool checkedOnces = false;

  bool canAccessFleet = false;
  bool isFleetAdmin = false;
  bool isLoading = false;

  /// The check itself failed (network error, no session user) — as opposed
  /// to the server answering that the user has no Fleet group. A failure is
  /// not a verdict: it must never be treated as "access denied".
  bool permissionCheckFailed = false;

  /// The server confirmed this user is in neither Fleet group.
  bool get isAccessDenied =>
      checkedOnces && !isLoading && !permissionCheckFailed && !canAccessFleet;

  /// Raised by every new check and by a sign-out, so that an answer for the
  /// previous account is dropped.
  int _run = 0;

  bool get hasChecked => checkedOnces;
  bool get isChecking => isCheckingg;

  Future<void> _checkPermission() async {
    if (isCheckingg) return;
    final run = ++_run;

    isCheckingg = true;
    isLoading = true;
    permissionCheckFailed = false;
    notifyListeners();

    bool hasFleetAdmin = false;
    bool hasFleetUser = false;

    /// The session was revoked and the app is already heading to Server
    /// Setup: keep the loading state so no Access Denied card flashes first.
    bool sessionExpired = false;

    try {
      final client = await OdooSessionManager.getClient();
      final session = client?.sessionId;
      final userId = session?.userId;

      if (session?.userId == null) {
        canAccessFleet = false;
        isFleetAdmin = false;
        permissionCheckFailed = true;
        sessionExpired = await OdooSessionManager.expireIfRevoked();
        return;
      }

      final String serverVersionString = session!.serverVersion;

      final int majorVersion =
          int.tryParse(serverVersionString.split('.').first) ?? 0;
      if (majorVersion >= 18) {
        hasFleetAdmin = await OdooSessionManager.callKwWithCompany({
          'model': 'res.users',
          'method': 'has_group',
          'args': [
            [userId],
            'fleet.fleet_group_manager',
          ],
        });

        hasFleetUser = await OdooSessionManager.callKwWithCompany({
          'model': 'res.users',
          'method': 'has_group',
          'args': [
            [userId],
            'fleet.fleet_group_user',
          ],
        });
      } else {
        hasFleetAdmin = await OdooSessionManager.callKwWithCompany({
          'model': 'res.users',
          'method': 'has_group',
          'args': ['fleet.fleet_group_manager'],
        });

        hasFleetUser = await OdooSessionManager.callKwWithCompany({
          'model': 'res.users',
          'method': 'has_group',
          'args': ['fleet.fleet_group_user'],
        });
      }
      if (run != _run) return;
      isFleetAdmin = hasFleetAdmin;
      canAccessFleet = hasFleetAdmin || hasFleetUser;
    } catch (_) {
      if (run != _run) return;
      canAccessFleet = false;
      isFleetAdmin = false;
      permissionCheckFailed = true;

      /// An unexplained failure may be a session the server has revoked
      /// (e.g. "Log out from all devices"); if so, sign out instead of
      /// leaving the user on an Access Denied card.
      sessionExpired = await OdooSessionManager.expireIfRevoked();
    } finally {
      if (run == _run) {
        isCheckingg = false;
        checkedOnces = !sessionExpired;
        isLoading = sessionExpired;
        notifyListeners();
      }
    }
  }

  Future<void> refreshFleetPermission() async {
    checkedOnces = false;
    isCheckingg = false;
    isLoading = false;
    canAccessFleet = false;
    notifyListeners();
    await _checkPermission();
  }

  Future<void> refreshPermission() async {
    checkedOnces = false;
    await _checkPermission();
  }

  /// Resolves once the permission is known. If another caller already has a
  /// check in flight this waits for it instead of returning early — callers
  /// read [canAccessFleet] straight after, and an early return left it at its
  /// unresolved default (false), so a page that raced the check treated the
  /// user as denied and never loaded its data.
  Future<void> ensurePermissionChecked() async {
    if (checkedOnces) return;
    if (!isCheckingg) {
      await _checkPermission();
      return;
    }
    while (isCheckingg) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
  }

  /// Alias kept for callers that read better as "wait until resolved".
  Future<void> ensureResolved() => ensurePermissionChecked();

  void allowAllForTest() {
    canAccessFleet = true;
  }

  /// Forgets the answer for the account that is signing out.
  void clearOnLogout() {
    _run++;
    isFleetAdmin = false;
    checkedOnces = false;
    isCheckingg = false;
    canAccessFleet = false;
    isLoading = false;
    permissionCheckFailed = false;
    notifyListeners();
  }
}
