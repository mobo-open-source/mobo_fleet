import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/dashboard/dashboard_provider.dart';
import 'package:mobo_projects/features/drivers/drivers_page_provider.dart';
import 'package:mobo_projects/features/vehicles/vehicles_provider.dart';
import 'package:provider/provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';

/// Owns which shell tab is showing, so anything *inside* the shell — the
/// dashboard tiles, most notably — can move between tabs instead of pushing a
/// second [BottomNavigationBarPage] onto the navigator and stacking shells.
class BottomNavigationBarProvider extends ChangeNotifier {
  int index = 0;

  /// Which Activity sub-tab to open (see `ActivityTabs`), and optionally the
  /// vehicle to scope it to. Both only mean anything while [index] is the
  /// Activity tab, and are dropped the moment another tab is selected.
  int? activityTabIndex;
  int? vehicleId;

  /// Filter to preselect on the Activity sub-tab, and a counter bumped on
  /// every targeted open so the page is rebuilt (and re-filtered) even when
  /// the same sub-tab is opened twice in a row.
  String? activityFilter;
  int activityNonce = 0;

  screenIndex(int clickedIndex) {
    openTab(clickedIndex);
  }

  /// Show [tabIndex]. Pass [activityTabIndex]/[vehicleId] to land on a
  /// particular Activity sub-tab, e.g. the contract log for one vehicle.
  void openTab(
    int tabIndex, {
    int? activityTabIndex,
    int? vehicleId,
    String? activityFilter,
  }) {
    _assign(tabIndex, activityTabIndex, vehicleId);
    this.activityFilter = tabIndex == FleetTabs.activity
        ? activityFilter
        : null;
    if (tabIndex == FleetTabs.activity && activityTabIndex != null) {
      activityNonce++;
    }
    notifyListeners();
  }

  /// Same assignment, but silent — the shell calls this from `initState` to
  /// apply its constructor arguments, before anything is listening.
  void seedTab(int tabIndex, {int? activityTabIndex, int? vehicleId}) {
    _assign(tabIndex, activityTabIndex, vehicleId);
  }

  void _assign(int tabIndex, int? activityTab, int? vehicle) {
    index = tabIndex;
    final bool isActivity = tabIndex == FleetTabs.activity;
    activityTabIndex = isActivity ? activityTab : null;
    vehicleId = isActivity ? vehicle : null;
  }

  Future<void> refreshAll(BuildContext context) async {
    await Future.wait([
      context.read<DashboardProvider>().refreshDashboard(context),
      context.read<VehiclesProvider>().refreshVehicles(),
      context.read<DriversPageProvider>().fetchDrivers(),
      context.read<ActivityPageProvider>().onRefresh(),
    ]);
  }

  void clearOnLogout() {
    _assign(FleetTabs.dashboard, null, null);
  }
}
