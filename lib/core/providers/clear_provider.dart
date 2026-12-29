import 'package:flutter/material.dart';
import 'package:mobo_projects/core/services/fleet_capabilities.dart';
import 'package:mobo_projects/core/services/fleet_fuel_types.dart';
import 'package:mobo_projects/core/services/odoo_field_support.dart';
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

/// Empties every provider when the account changes, so nothing of the previous
/// one is shown to the next, or sent to it.
class ClearProviders {
  const ClearProviders._();

  /// Takes the providers from [context] now, and returns the function that
  /// empties them. For callers with an `await` in between: the returned
  /// function works even when the screen behind [context] is gone by then.
  static VoidCallback capture(BuildContext context) {
    final clears = <VoidCallback>[
      context.read<AddOdometerLogProvider>().clearOnLogout,
      context.read<AddServiceFuelLogProvider>().clearOnLogout,
      context.read<AddContractsLogProvider>().clearOnLogout,
      context.read<ActivityPageProvider>().clearOnLogout,
      context.read<BottomNavigationBarProvider>().clearOnLogout,
      context.read<VehiclesProvider>().clearOnLogout,
      context.read<DashboardProvider>().clearOnLogout,
      context.read<DriversPageProvider>().clearOnLogout,
      context.read<AddDriverProvider>().clearOnLogout,
      context.read<VehiclesDetailsProvider>().clearOnLogout,
      context.read<FleetPermissionProvider>().clearOnLogout,
      context.read<ProfileProvider>().resetState,
      context.read<CompanyProvider>().reset,
    ];

    return () {
      for (final clear in clears) {
        clear();
      }

      /// The next session may be a different database — a different Odoo
      /// series, or a different set of optional modules installed — so every
      /// probed answer about what the server supports must not carry over.
      FleetCapabilities.reset();
      FleetFuelTypes.reset();
      OdooFieldSupport.reset();
    };
  }

  /// [capture] and empty at once, while [context] is still in the tree.
  static Future<void> clearAllProviders(BuildContext context) async =>
      capture(context)();
}
