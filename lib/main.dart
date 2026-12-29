import 'package:flutter/material.dart';
import 'package:mobo_projects/core/utils/device_user_agent.dart';
import 'package:mobo_projects/core/designs/theme_data.dart';
import 'package:mobo_projects/core/globalkey/global_keys.dart';
import 'package:mobo_projects/core/security/app_lock.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/add_contracts/add_contracts_log_page.dart';
import 'package:mobo_projects/features/add_contracts/add_contracts_log_provider.dart';
import 'package:mobo_projects/features/add_odometer/add_odometer_log_page.dart';
import 'package:mobo_projects/features/add_odometer/add_odometer_log_provider.dart';
import 'package:mobo_projects/features/add_service_fuel/add_service_fuel_log_page.dart';
import 'package:mobo_projects/features/add_service_fuel/add_service_fuel_log_provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/bottom_navigation_bar/bottom_navigation_bar_provider.dart';
import 'package:mobo_projects/features/dashboard/dashboard_page.dart';
import 'package:mobo_projects/features/drivers/add_driver_provider.dart';
import 'package:mobo_projects/features/drivers/drivers_details_page.dart';
import 'package:mobo_projects/features/drivers/drivers_page_provider.dart';
import 'package:mobo_projects/features/onboarding/splash_screen.dart';
import 'package:mobo_projects/features/vehicles/vehicles_provider.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:mobo_projects/core/providers/logout_view_model.dart';
import 'package:mobo_projects/core/services/connectivity_service.dart';
import 'package:mobo_projects/core/services/session_service.dart';
import 'package:mobo_projects/core/theme/theme_provider.dart';
import 'package:mobo_projects/features/company/providers/company_provider.dart';
import 'package:mobo_projects/features/login/pages/server_setup_screen.dart';
import 'package:mobo_projects/features/login/providers/login_provider.dart';
import 'package:mobo_projects/features/profile/providers/profile_provider.dart';
import 'package:mobo_projects/features/settings/providers/settings_provider.dart';
import 'package:mobo_projects/shared/services/review_service.dart';
import 'package:mobo_projects/shared/widgets/connectivity_listener_widget.dart';
import 'package:provider/provider.dart';
import 'features/dashboard/dashboard_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  /// Name this phone in Odoo's Devices list (instead of "Unknown Unknown").
  await DeviceUserAgent.install();

  /// Start reachability monitoring before the first frame so every consumer
  /// (banner, snackbars, providers) shares one self-healing source of truth.
  ConnectivityService.instance.startMonitoring();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LoginProvider()),
        ChangeNotifierProvider(create: (_) => FleetPermissionProvider()),
        ChangeNotifierProvider(create: (_) => BottomNavigationBarProvider()),
        ChangeNotifierProvider(create: (_) => VehiclesProvider()),
        ChangeNotifierProvider(create: (_) => DashboardProvider()),
        ChangeNotifierProvider(create: (_) => DriversPageProvider()),
        ChangeNotifierProvider(create: (_) => AddDriverProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => LogoutViewModel()),
        ChangeNotifierProvider(create: (_) => ActivityPageProvider()),
        ChangeNotifierProvider(create: (_) => AddServiceFuelLogProvider()),
        ChangeNotifierProvider(create: (_) => VehiclesDetailsProvider()),
        ChangeNotifierProvider(create: (_) => AddOdometerLogProvider()),
        ChangeNotifierProvider(create: (_) => AddContractsLogProvider()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider<SessionService>.value(
          value: SessionService.instance,
        ),
        ChangeNotifierProvider(
          create: (_) {
            final p = CompanyProvider();

            /// Kick off initial load from server; will show loading in selector
            p.initialize();
            return p;
          },
        ),
      ],
      child: // const SingleButtonPage(),
          const MyApp(),
    ),
  );
}

/// The root widget: providers, themes and routes.
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final AppLock _appLock = AppLock();

  @override
  void initState() {
    super.initState();

    /// Before MaterialApp adds its own, so a locked app gets Back first.
    WidgetsBinding.instance.addObserver(_appLock);

    /// Track app open for review system after a delay to ensure activity is ready
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(seconds: 2), () {
        ReviewService().trackAppOpen();
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(_appLock);
    _appLock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(
      builder: (context, provider, child) {
        return MaterialApp(
          navigatorKey: navigatorKey,
          scaffoldMessengerKey: scaffoldMessengerKey,
          themeMode: provider.themeMode,
          darkTheme: AppTheme.darkTheme,
          theme: AppTheme.lightTheme,
          debugShowCheckedModeBanner: false,

          /// Surfaces the offline / back-online / server-unreachable snackbars
          /// app-wide. Without this the handler was never initialised, so a
          /// dropped connection failed silently.
          ///
          /// Also applies one app-wide, device-width-aware text scale (see
          /// `ResponsiveUtils`) on top of whatever the OS accessibility text
          /// size already is, rather than each of a handful of screens
          /// declaring its own local, duplicated scaling helper. Clamped at
          /// both ends so an unusual combination (e.g. a phone-width device
          /// with the OS's max accessibility text size) can't blow past a
          /// safe range and break layouts.
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final systemFactor = mq.textScaler.scale(1.0);
            final deviceWidthFactor = (mq.size.width / 390.0).clamp(0.9, 1.15);
            final combinedFactor = (systemFactor * deviceWidthFactor).clamp(
              0.85,
              1.6,
            );
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(combinedFactor)),
              child: AppLockGate(
                lock: _appLock,
                child: ConnectivityListenerWidget(
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            );
          },
          home: const SplashScreen(),
          routes: {
            '/driverDetails': (context) => DriversDetailsPage(),
            '/addFuelLog': (context) => AddServiceFuelLogPage(),
            '/server_setup': (context) {
              final args = ModalRoute.of(context)?.settings.arguments;
              return ServerSetupScreen(
                initialErrorMessage: args is Map<String, dynamic>
                    ? args['initialErrorMessage'] as String?
                    : null,
              );
            },
            '/home': (_) => const DashboardPage(),
            '/addOdometerLog': (_) => const AddOdometerLogPage(),
            '/addContractLog': (_) => const AddContractsLogPage(),
          },
        );
      },
    );
  }
}
