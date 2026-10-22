import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:mobo_projects/features/bottom_navigation_bar/bottom_navigation_bar_page.dart';
import 'package:mobo_projects/features/company/providers/company_provider.dart';
import 'package:mobo_projects/features/module_check/module_check_dialog.dart';
import 'package:mobo_projects/features/profile/providers/profile_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'shared/widgets/loaders/loading_indicator.dart';
import 'features/login/pages/server_setup_screen.dart';
import 'features/login/pages/app_lock_screen.dart';
import 'core/services/session_service.dart';
import 'core/services/database_expiry_service.dart';
import 'core/services/odoo_session_manager.dart';
import 'core/services/biometric_context_service.dart';
import 'core/routing/page_transition.dart';
import 'core/services/connectivity_service.dart';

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

    /// Start monitoring connectivity centrallya
    ConnectivityService.instance.startMonitoring();
    _initFuture = _checkAuthStatus();
  }

  Future<Map<String, dynamic>> _checkAuthStatus() async {
    await SessionService.instance.initialize();
    final prefs = await SharedPreferences.getInstance();
    final isLoggedInPref = prefs.getBool('isLoggedIn') ?? false;

    bool sessionValid = false;
    if (isLoggedInPref) {
      sessionValid = await OdooSessionManager.isSessionValid();
    }

    final isLoggedIn = isLoggedInPref && sessionValid;
    final biometricEnabled = prefs.getBool('biometric_enabled') ?? false;

    if (isLoggedIn) {
      sessionValid = await OdooSessionManager.isSessionValid();
      if (!sessionValid) {
      } else {
        /// Extra safeguard: ensure we can actually authenticate a client.
        /// If this fails due to temporary connectivity or server issues, DO NOT logout.
        /// Let the app proceed so the user can retry inside the app.
        try {
          final client = await OdooSessionManager.getClientEnsured();
          final sessionInfo = await client.callRPC(
            '/web/session/get_session_info',
            'call',
            {},
          );

          /// company_id is usually in: sessionInfo['user_companies']['current_company']
          final currentCompany = sessionInfo;
        } catch (e) {
          /// Intentionally do not clear session here.
        }
      }
    }

    /// If logged in and session is valid, check if the Fleet module is installed
    bool inventoryInstalled = false;

    String? databaseExpiredMessage;

    /// 1st: database expiry, ahead of the Fleet-module probe below. Odoo only
    /// starts refusing NEW logins once a database is truly expired, so a
    /// restored session would otherwise keep working until the next login
    /// attempt. Logged out here so it is not treated as logged-in from this
    /// point on, and the module check is skipped altogether.
    if (isLoggedIn && sessionValid) {
      if (await DatabaseExpiryService.enforceOnActiveSession()) {
        databaseExpiredMessage = DatabaseExpiredException.message;
      }
    }

    /// 2nd: the Fleet module is installed.
    if (isLoggedIn && sessionValid && databaseExpiredMessage == null) {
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
      Object? lastError;
      for (var attempt = 0; attempt < 2 && !inventoryInstalled; attempt++) {
        if (attempt > 0) {
          await Future.delayed(const Duration(seconds: 1));
        }
        try {
          final result = await OdooSessionManager.callKwWithCompany({
            'model': 'fleet.vehicle',
            'method': 'fields_get',
            'args': [
              ['id'],
              ['type'],
            ],
            'kwargs': {},
          });

          inventoryInstalled = result is Map && result.containsKey('id');
          lastError = null;
        } catch (e) {
          lastError = e;
        }
      }

      if (lastError != null) {
        inventoryInstalled = !_isModuleDefinitelyMissing(lastError);
      }

      if (inventoryInstalled) {
        try {
          final sessionService = SessionService.instance;
          final currentSession = await OdooSessionManager.getCurrentSession();

          if (currentSession != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              context.read<CompanyProvider>().initialize();
              context.read<ProfileProvider>().fetchUserProfile();
            });
            await sessionService.storeAccount(
              currentSession,
              currentSession.password,
              markAsCurrent: true,
            );
          }
        } catch (e) {}
      }
    }

    return {
      'isLoggedIn': isLoggedIn && databaseExpiredMessage == null,
      'biometricEnabled': biometricEnabled,
      'inventoryInstalled': inventoryInstalled,
      'databaseExpiredMessage': databaseExpiredMessage,
    };
  }

  /// True only for signals that `fleet.vehicle` genuinely doesn't exist on
  /// this server — a `KeyError` on the model name, or an explicit "model ...
  /// not found/does not exist" message, mirroring `OdooErrorMapper`'s own
  /// detection. Everything else (timeouts, dropped connections, a 500 from a
  /// momentarily overloaded server, an unrecognized error shape) is treated
  /// as "can't tell right now" rather than "not installed", since the user
  /// already has a valid, previously-working session.
  bool _isModuleDefinitelyMissing(Object error) {
    final raw = error.toString();
    if (RegExp(r"KeyError: '?fleet\.vehicle'?").hasMatch(raw)) return true;
    if (raw.contains('fleet.vehicle') &&
        (raw.contains('not found') || raw.contains('does not exist'))) {
      return true;
    }
    return false;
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
            WidgetsBinding.instance.addPostFrameCallback((_) {
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (_) => const ModuleCheckDialog(),
              );
            });

            return ServerSetupScreen();

            /// 👇 Login screen stays in the background
            // return const BottomNavigationBarPage();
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
