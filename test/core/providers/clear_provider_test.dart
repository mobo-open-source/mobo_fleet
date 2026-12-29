import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/providers/clear_provider.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/add_contracts/add_contracts_log_provider.dart';
import 'package:mobo_projects/features/add_odometer/add_odometer_log_provider.dart';
import 'package:mobo_projects/features/add_service_fuel/add_service_fuel_log_provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/bottom_navigation_bar/bottom_navigation_bar_provider.dart';
import 'package:mobo_projects/features/company/providers/company_provider.dart';
import 'package:mobo_projects/features/dashboard/dashboard_provider.dart';
import 'package:mobo_projects/features/drivers/add_driver_provider.dart';
import 'package:mobo_projects/features/drivers/drivers_page_provider.dart';
import 'package:mobo_projects/features/profile/providers/profile_provider.dart';
import 'package:mobo_projects/features/vehicles/vehicles_provider.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Profile extends ProfileProvider {
  int resets = 0;

  @override
  void resetState() {
    resets++;
    super.resetState();
  }
}

class _Companies extends CompanyProvider {
  int resets = 0;

  @override
  void reset() {
    resets++;
    super.reset();
  }
}

/// Changing account empties the profile and the companies too, also when the
/// screen that asked for it is gone by then.
void main() {
  testWidgets('the captured function works after the screen is gone', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final profile = _Profile();
    final companies = _Companies();
    late VoidCallback clear;
    var showScreen = true;
    late StateSetter rebuild;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AddOdometerLogProvider()),
          ChangeNotifierProvider(create: (_) => AddServiceFuelLogProvider()),
          ChangeNotifierProvider(create: (_) => AddContractsLogProvider()),
          ChangeNotifierProvider(create: (_) => ActivityPageProvider()),
          ChangeNotifierProvider(create: (_) => BottomNavigationBarProvider()),
          ChangeNotifierProvider(create: (_) => VehiclesProvider()),
          ChangeNotifierProvider(create: (_) => DashboardProvider()),
          ChangeNotifierProvider(create: (_) => DriversPageProvider()),
          ChangeNotifierProvider(create: (_) => AddDriverProvider()),
          ChangeNotifierProvider(create: (_) => VehiclesDetailsProvider()),
          ChangeNotifierProvider(create: (_) => FleetPermissionProvider()),
          ChangeNotifierProvider<ProfileProvider>(create: (_) => profile),
          ChangeNotifierProvider<CompanyProvider>(create: (_) => companies),
        ],
        child: StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            if (!showScreen) return const SizedBox.shrink();
            return Builder(
              builder: (context) {
                clear = ClearProviders.capture(context);
                return const SizedBox.shrink();
              },
            );
          },
        ),
      ),
    );
    rebuild(() => showScreen = false);
    await tester.pump();
    expect(profile.resets, 0);

    clear();
    expect(profile.resets, 1);
    expect(companies.resets, 1);
    await tester.pump();
  });
}
