import 'dart:convert';
import 'dart:developer';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/models/model_fleet_dashboard_data.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/core/services/fleet_fuel_types.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:provider/provider.dart';

class DashboardProvider extends ChangeNotifier {
  bool isDashboardDataLoading = false;
  bool _isDisposed = false;

  ModelFleetDashboardData? modelFleetDashboardData;

  Uint8List? uint8list;

  String userName = "";
  String greetings = "";

  final today = DateTime.now();

  late final startOfMonth = DateTime(today.year, today.month, 1);
  late final endOfMonth = DateTime(today.year, today.month + 1, 0);

  String formatDate(DateTime d) =>
      "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";

  void safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  /// Call Kw
  Future<dynamic> _callKw(Map<String, dynamic> params) async {
    return await OdooSessionManager.callKwWithCompany(params);
  }

  /// Greetings
  void setGreetings() {
    final hour = DateTime.now().hour;
    greetings = hour < 12
        ? "Morning"
        : hour < 18
        ? "Afternoon"
        : "Evening";
  }

  /// Fetch user details
  Future<void> fetchUserDetails(int userId) async {
    final List users = await _callKw({
      'model': 'res.users',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['id', '=', userId],
        ],
        'fields': ['name', 'image_1920'],
      },
    });

    if (users.isNotEmpty) {
      userName = users.first['name'] ?? "-";
      final img = users.first['image_1920'];
      if (img is String && img.isNotEmpty) {
        uint8list = base64Decode(img);
      } else {
        uint8list = null;
      }
    }
    safeNotify();
  }

  /// Dashboard Clear
  void clearDashboard() {
    modelFleetDashboardData = null;
    userName = "";
    uint8list = null;
    greetings = "";
    isDashboardDataLoading = false;
    notifyListeners();
  }

  /// Count calling
  Future<int> _count(String model, List domain) async {
    return await _callKw({
      'model': model,
      'method': 'search_count',
      'args': [domain],
      'kwargs': {},
    });
  }

  /// Fetch total service and Repair amount
  Future<num> _sumAmount(List domain) async {
    final List logs = await _callKw({
      'model': 'fleet.vehicle.log.services',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': domain,
        'fields': ['amount'],
      },
    });
    return logs.fold<num>(0, (s, e) => s + (e['amount'] ?? 0));
  }

  /// All-time sum of `fleet.vehicle.log.contract.amount` — the third slice
  /// of the Cost Analysis category breakdown.
  Future<num> _sumContractAmount() async {
    final List logs = await _callKw({
      'model': 'fleet.vehicle.log.contract',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [],
        'fields': ['amount'],
      },
    });
    return logs.fold<num>(0, (s, e) => s + (e['amount'] ?? 0));
  }

  /// `YYYY-MM` — the same shape as the first seven characters of Odoo's
  /// `YYYY-MM-DD` date strings, so a bucket key and a record's key are
  /// directly comparable.
  static String _monthKey(DateTime d) =>
      "${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}";

  /// Total fleet cost per calendar month for the last 6 months (this month
  /// included), oldest first. Sourced from `fleet.vehicle.log.services`
  /// only (not contracts) — that model's `date` is set on every record,
  /// where a contract log's cost `date` is optional and often left blank,
  /// which would make month buckets built from it unreliable.
  Future<List<MonthlyCostPoint>> _fetchMonthlyCostTrend() async {
    final firstOfThisMonth = DateTime(today.year, today.month, 1);
    final windowStart = DateTime(
      firstOfThisMonth.year,
      firstOfThisMonth.month - 5,
      1,
    );
    final dateField = await OdooSessionManager.fleetServiceDateField();

    final List logs = await _callKw({
      'model': 'fleet.vehicle.log.services',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          [dateField, '>=', formatDate(windowStart)],
        ],
        'fields': [dateField, 'amount'],
      },
    });

    /// Keyed by the bucket month's *own* year, not [windowStart]'s: a window
    /// that crosses New Year (any run between January and May) rolls past
    /// December, and pinning the year to the window's start made those buckets
    /// read `2025-01` while the records key to `2026-01`, so the newest one or
    /// two months silently summed to zero.
    final Map<String, double> totalsByMonth = {
      for (int i = 0; i < 6; i++)
        _monthKey(DateTime(windowStart.year, windowStart.month + i, 1)): 0.0,
    };

    for (final log in logs) {
      final dateStr = log[dateField];
      if (dateStr is! String || dateStr.length < 7) continue;
      final key = dateStr.substring(0, 7);
      if (!totalsByMonth.containsKey(key)) continue;
      totalsByMonth[key] =
          totalsByMonth[key]! + ((log['amount'] as num?)?.toDouble() ?? 0.0);
    }

    const monthAbbrev = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return totalsByMonth.entries.map((entry) {
      final month = int.parse(entry.key.split('-').last);
      return MonthlyCostPoint(
        monthLabel: monthAbbrev[month - 1],
        amount: entry.value,
      );
    }).toList();
  }

  /// Fetch Dashboard Data
  Future<void> fetchDashboardNewData(
    BuildContext context, {
    bool forceRefresh = false,
  }) async {
    if (modelFleetDashboardData != null && !forceRefresh) return;

    isDashboardDataLoading = true;
    safeNotify();

    try {
      final dateField = await OdooSessionManager.fleetServiceDateField();

      final int totalVehicles = await _count('fleet.vehicle', []);

      final int activeDrivers = await _count('res.partner', []);

      final int vehiclesInService = await _count(
        'fleet.vehicle.log.services',
        [],
      );

      final int vehiclesInUse = await _count('fleet.vehicle', [
        ['active', '=', true],
        ['driver_id', '!=', false],
      ]);

      final num monthlyFleetCost = await _sumAmount([
        [dateField, '>=', formatDate(startOfMonth)],
        [dateField, '<=', formatDate(endOfMonth)],
      ]);

      /// Fuel is identified by service-type id, not by name: no stock type is
      /// literally called "Fuel", so the old `['service_type_id.name','=','Fuel']`
      /// matched nothing and this figure was permanently 0. See [FleetFuelTypes].
      final List<int> fuelTypeIds = await FleetFuelTypes.ids();

      /// With nothing configured as fuel the total is 0 by definition — don't
      /// send Odoo an empty `in` list to find that out.
      final num fuelCost = fuelTypeIds.isEmpty
          ? 0
          : await _sumAmount([
              ['service_type_id', 'in', fuelTypeIds],
            ]);

      /// Fuel logs are rows in this same model, so they have to come out of
      /// the Service & Repair slice — otherwise the two figures overlap and
      /// the cost breakdown sums to more than the fleet actually spent.
      final num serviceAndRepairCost = fuelTypeIds.isEmpty
          ? await _sumAmount([])
          : await _sumAmount([
              ['service_type_id', 'not in', fuelTypeIds],
            ]);

      final num contractCost = await _sumContractAmount();

      final List<MonthlyCostPoint> monthlyCostTrend =
          await _fetchMonthlyCostTrend();

      final int contractRenewal = await _count('fleet.vehicle.log.contract', [
        ['state', '=', 'expired'],
      ]);

      final int serviceDues = await _count('fleet.vehicle.log.services', [
        [
          'state',
          'in',
          ['new', 'running'],
        ],
      ]);

      final int insuranceExpiry = await _count('fleet.vehicle.log.contract', [
        ['cost_subtype_id.name', '=', 'Insurance'],
        ['expiration_date', '<', formatDate(DateTime.now())],
      ]);

      modelFleetDashboardData = ModelFleetDashboardData(
        quickStats: QuickStats(
          totalVehicles: totalVehicles,
          activeDrivers: activeDrivers,
          vehiclesInService: vehiclesInService,
          vehiclesInUse: vehiclesInUse,
        ),
        costOverview: CostOverview(
          monthlyFleetCost: monthlyFleetCost,
          fuelCost: fuelCost,
          serviceAndRepairCost: serviceAndRepairCost,
          contractCost: contractCost,
        ),
        upcoming: Upcoming(
          contractRenewal: contractRenewal,
          serviceDues: serviceDues,
          insuranceExpiry: insuranceExpiry,
        ),
        monthlyCostTrend: monthlyCostTrend,
      );
    } catch (e) {
    } finally {
      isDashboardDataLoading = false;
      safeNotify();
    }
  }

  /// Refresh Dashboard
  Future<void> refreshDashboard(BuildContext context) async {
    final fleetPerm = context.read<FleetPermissionProvider>();
    await fleetPerm.refreshFleetPermission();
    if (!fleetPerm.canAccessFleet) {
      clearDashboard();
      return;
    }
    clearDashboard();
    await fetchDashboardNewData(context, forceRefresh: true);
    final session = await OdooSessionManager.getCurrentSession();
    if (session?.userId != null) {
      await fetchUserDetails(session!.userId!);
      setGreetings();
    }
    safeNotify();
  }

  /// Clear on Logout
  ///
  /// Also runs on every account switch (see `ClearProviders.clearAllProviders`),
  /// not just a real sign-out. `userName` must land on `""`, matching
  /// `clearDashboard()` — `buildWelcomeCard`'s shimmer is gated on
  /// `userName.isEmpty` while the incoming account's own name/avatar are
  /// still loading; a non-empty placeholder here (this used to be `"-"`)
  /// made that check pass early, so the greeting card rendered
  /// `"Good !"` next to a bare "?" avatar for a moment instead of shimmering.
  void clearOnLogout() {
    modelFleetDashboardData = null;
    userName = "";
    uint8list = null;
    greetings = "";
    isDashboardDataLoading = false;
    notifyListeners();
  }

  /// Icon handle for user profile
  Widget iconHandle({required Color color}) {
    return HugeIcon(
      icon: HugeIcons.strokeRoundedUserCircle02,
      size: 35,
      color: color,
    );
  }

  /// Dispose
  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
    clearDashboard();
  }
}
