import 'package:flutter/material.dart';
import 'package:mobo_projects/features/bottom_navigation_bar/bottom_navigation_bar_page.dart';
import 'package:mobo_projects/features/company/providers/company_provider.dart';
import 'package:mobo_projects/features/module_check/module_check_dialog.dart';
import 'package:mobo_projects/features/module_check/access_denied_dialog.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/profile/providers/profile_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'shared/widgets/loaders/loading_indicator.dart';
import 'features/login/pages/server_setup_screen.dart';
import 'features/login/pages/app_lock_screen.dart';
import 'core/services/session_service.dart';
import 'core/utils/database_expiry.dart';
import 'core/services/odoo_session_manager.dart';
import 'core/services/fleet_access_gate.dart';
import 'core/services/biometric_context_service.dart';
import 'core/routing/page_transition.dart';
import 'core/services/connectivity_service.dart';

/// Decides the first screen: onboarding, sign-in, the app lock or the app itself.
class AppEntry extends StatefulWidget {
  final bool skipBiometric;

  const AppEntry({super.key, this.skipBiometric = false});

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  late Future<Map<String, dynamic>> _initFuture;

  @override
  void initState() {
    super.initState();

    /// Start monitoring connectivity centrally
    ConnectivityService.instance.startMonitoring();
    _initFuture = _checkAuthStatus();
  }

  Future<Map<String, dynamic>> _checkAuthStatus() async {
    await SessionService.instance.initialize();
    final prefs = await SharedPreferences.getInstance();
    final isLoggedInPref = prefs.getBool('isLoggedIn') ?? false;

    final isLoggedIn = isLoggedInPref;
    final biometricEnabled = prefs.getBool('biometric_enabled') ?? false;

    /// The `get_session_info` answer below, kept for the database-expiry check
    /// further down so it costs no extra request. Stays null when the server
    /// does not answer: that never signs anyone out, and never holds up the
    /// start of the app for long.
    dynamic startupSessionInfo;
    if (isLoggedIn) {
      try {
        final client = await OdooSessionManager.getClientEnsured();
        startupSessionInfo = await client
            .callRPC('/web/session/get_session_info', 'call', {})
            .timeout(const Duration(seconds: 12));
      } catch (_) {
        // Offline, or the server is down: the app opens all the same.
      }
    }

    /// If logged in and session is valid, check if the Fleet module is installed
    bool inventoryInstalled = false;
    bool accessDenied = false;

    String? databaseExpiredMessage;

    /// 1st: database expiry, ahead of the Fleet-module probe below. Odoo only
    /// starts refusing NEW logins once a database is truly expired, so a
    /// restored session would otherwise keep working until the next login
    /// attempt. Read from the session info pinged above. Only the current
    /// account is signed out (other saved accounts are untouched), so it is
    /// not treated as logged-in from this point on, and the module check is
    /// skipped altogether.
    if (isLoggedIn) {
      final info = startupSessionInfo;
      if (info is Map && DatabaseExpiry.hasExpired(info['expiration_date'])) {
        await OdooSessionManager.logout();
        databaseExpiredMessage = DatabaseExpiredException.message;
      }
    }

    /// 2nd: the Fleet module is installed.
    if (isLoggedIn && databaseExpiredMessage == null) {
      /// `ir.module.module` is only readable by `base.group_system` — an
      /// ordinary fleet user querying it gets an AccessError, which is
      /// indistinguishable here from "not installed". That was showing the
      /// "Module Missing" dialog and forcing a re-login on every app
      /// restart for non-admin users even with Fleet installed. Probe
      /// `fleet.vehicle` itself instead: it's readable by anyone who can
      /// use this app, so a successful `fields_get` is proof enough that
      /// the module is installed and accessible. Same approach as
      /// `FleetCapabilities._probeHrFleet`.
      ///
      /// One retry, with any error other than a genuine "model doesn't
      /// exist" response treated as installed rather than missing: a cold
      /// server, a slow network, or any other transient hiccup on this one
      /// RPC was otherwise indistinguishable from the module actually being
      /// absent, and intermittently threw already-logged-in users into the
      /// "Module Missing" dialog on an ordinary app restart even though
      /// Fleet was there all along.
      inventoryInstalled = await FleetAccessGate.isModuleInstalled();

      /// 3rd: the user may use Fleet at all. Checked before the account is
      /// stored, so a refused account is never remembered. Only a confirmed
      /// denial (the server answered "no Fleet group") counts — a failed
      /// check never signs anyone out. Handled here, at sign-in, rather than
      /// after the home screen has already opened.
      if (inventoryInstalled && mounted) {
        final perm = context.read<FleetPermissionProvider>();
        await perm.refreshFleetPermission();
        if (perm.isAccessDenied) {
          accessDenied = true;
          await OdooSessionManager.logout();
          perm.clearOnLogout();
        }
      }

      if (inventoryInstalled && !accessDenied) {
        try {
          final sessionService = SessionService.instance;
          final currentSession = await OdooSessionManager.getCurrentSession();

          if (currentSession != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              context.read<CompanyProvider>().initialize();
              context.read<ProfileProvider>().fetchUserProfile();
            });
            await sessionService.storeAccount(
              currentSession,
              currentSession.password,
              markAsCurrent: true,
            );
          }
        } catch (_) {
          // Signed in all the same; the account is saved at the next start.
        }
      }
    }

    return {
      'isLoggedIn':
          isLoggedIn && databaseExpiredMessage == null && !accessDenied,
      'accessDenied': accessDenied,
      'biometricEnabled': biometricEnabled,
      'inventoryInstalled': inventoryInstalled,
      'databaseExpiredMessage': databaseExpiredMessage,
    };
  }

  bool _blockingDialogShown = false;

  /// Pops [dialog] over the current screen once. `build` runs again on every
  /// rebuild, which would otherwise stack a new copy each time.
  void _showOnce(Widget dialog) {
    if (_blockingDialogShown) return;
    _blockingDialogShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => dialog,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: LoadingIndicator()));
        }

        if (snapshot.hasError || snapshot.data == null) {
          return const ServerSetupScreen();
        }

        /// The restored session's database turned out to have expired --
        /// already logged out inside _checkAuthStatus, so just explain why
        /// and land on Server Setup (inline, like every other error there)
        /// instead of ever building the home shell.
        final databaseExpiredMessage =
            snapshot.data!['databaseExpiredMessage'] as String?;
        if (databaseExpiredMessage != null) {
          return ServerSetupScreen(initialErrorMessage: databaseExpiredMessage);
        }

        /// Signed in correctly but without any Fleet group: signed out, and
        /// explained over the URL screen exactly like a missing module.
        if (snapshot.data!['accessDenied'] == true) {
          _showOnce(const AccessDeniedDialog());
          return const ServerSetupScreen();
        }

        final isLoggedIn = snapshot.data!['isLoggedIn'] as bool;
        final biometricEnabled = snapshot.data!['biometricEnabled'] as bool;
        final inventoryInstalled =
            snapshot.data!['inventoryInstalled'] as bool? ?? false;

        /// Check if biometric should be skipped
        final biometricContext = BiometricContextService();
        final shouldSkipBiometric =
            widget.skipBiometric || biometricContext.shouldSkipBiometric;

        /// Show biometric lock screen if enabled and logged in
        if (biometricEnabled &&
            isLoggedIn &&
            !shouldSkipBiometric &&
            inventoryInstalled) {
          return AppLockScreen(
            onAuthenticationSuccess: () {
              /// After biometric unlock, re-enter AppEntry (skipping biometric)
              /// so that startup checks (including inventory module check)
              /// can run and route either to HomeScaffold or MissingInventoryScreen.
              Navigator.pushReplacement(
                context,
                dynamicRoute(context, const AppEntry(skipBiometric: true)),
              );
            },
          );
        } else if (isLoggedIn) {
          /// If logged in but inventory not installed, show guidance screen

          if (!inventoryInstalled) {
            _showOnce(const ModuleCheckDialog());

            return ServerSetupScreen();
          }

          /// No biometric, go directly to app
          return const BottomNavigationBarPage();
        }

        /// Not logged in, show login screen
        return const ServerSetupScreen();
      },
    );
  }
}
