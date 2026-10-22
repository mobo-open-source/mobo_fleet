import 'dart:async';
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

  DashboardProvider() {
    OdooSessionManager.dataWriteSignal.addListener(_onDataWritten);
  }

  Timer? _writeDebounce;
  bool _silentRefreshing = false;
  bool _refreshAgain = false;

  /// A fleet record or partner was just created/changed/deleted somewhere in
  /// the app: re-read the dashboard in the background (no shimmer, the current
  /// figures stay on screen until the new ones arrive). Debounced so a save
  /// that issues several writes triggers one refresh.
  void _onDataWritten() {
    if (modelFleetDashboardData == null) return;
    _writeDebounce?.cancel();
    _writeDebounce = Timer(const Duration(milliseconds: 700), _silentRefresh);
  }

  Future<void> _silentRefresh() async {
    if (_isDisposed || modelFleetDashboardData == null) return;
    if (_silentRefreshing || isDashboardDataLoading) {
      _refreshAgain = true;
      return;
    }
    _silentRefreshing = true;
    try {
      await fetchDashboardNewData(null, forceRefresh: true, silent: true);
    } finally {
      _silentRefreshing = false;
      if (_refreshAgain) {
        _refreshAgain = false;
        _writeDebounce?.cancel();
        _writeDebounce = Timer(
          const Duration(milliseconds: 300),
          _silentRefresh,
        );
      }
    }
  }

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

  /// Cost Overview period toggle: false = this month, true = today.
  bool showTodayCost = false;

  void setShowTodayCost(bool value) {
    if (showTodayCost == value) return;
    showTodayCost = value;
    safeNotify();
  }

  /// Every contract log, with just the fields the cost maths needs. Fetched
  /// once per dashboard load and priced locally for each period, since the
  /// recurring cost of a contract depends on how its start/expiry dates
  /// overlap the period rather than on a single date to filter by.
  Future<List<Map<String, dynamic>>> _fetchContracts() async {
    final List logs = await _callKw({
      'model': 'fleet.vehicle.log.contract',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [],
        'fields': [
          'amount',
          'date',
          'start_date',
          'expiration_date',
          'cost_generated',
          'cost_frequency',
        ],
      },
    });
    return logs.cast<Map<String, dynamic>>();
  }

  static DateTime? _parseDay(dynamic v) {
    if (v is! String || v.length < 10) return null;
    final d = DateTime.tryParse(v.substring(0, 10));
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  /// Contract cost falling in the inclusive [from]..[to] range, following the
  /// same rules as Odoo's own Costs Analysis report so the two agree:
  ///  * the one-off `amount`, dated by the cost `date` (or `start_date` when
  ///    the optional cost date is blank);
  ///  * `daily` recurring cost × the days the contract overlaps the range;
  ///  * `monthly` recurring cost once for each month the contract spans;
  ///  * `yearly` recurring cost in the month of the contract's anniversary.
  /// Monthly and yearly costs are billed per month, so they only count when
  /// [wholeMonth] is true — a single day (the Today view) gets one-off and
  /// daily costs only.
  num _contractCostInRange(
    List<Map<String, dynamic>> contracts,
    DateTime from,
    DateTime to, {
    required bool wholeMonth,
  }) {
    final start0 = DateTime(from.year, from.month, from.day);
    final end0 = DateTime(to.year, to.month, to.day);
    final monthStart = DateTime(from.year, from.month, 1);
    num total = 0;

    for (final c in contracts) {
      final amount = (c['amount'] as num?) ?? 0;
      final recurring = (c['cost_generated'] as num?) ?? 0;
      final date = _parseDay(c['date']);
      final start = _parseDay(c['start_date']);
      final expiry = _parseDay(c['expiration_date']);
      final freq = c['cost_frequency'];

      final anchor = date ?? start;
      if (anchor != null && !anchor.isBefore(start0) && !anchor.isAfter(end0)) {
        total += amount;
      }

      if (recurring == 0 || start == null || expiry == null) continue;

      if (freq == 'daily') {
        final overlapStart = start.isAfter(start0) ? start : start0;
        final rangeEnd = end0.add(const Duration(days: 1));
        final overlapEnd = expiry.isBefore(rangeEnd) ? expiry : rangeEnd;
        final days = overlapEnd.difference(overlapStart).inDays;
        if (days > 0) total += recurring * days;
      } else if (wholeMonth &&
          !monthStart.isBefore(DateTime(start.year, start.month, 1)) &&
          !monthStart.isAfter(DateTime(expiry.year, expiry.month, 1))) {
        if (freq == 'monthly') {
          total += recurring;
        } else if (freq == 'yearly' && (anchor ?? start).month == from.month) {
          total += recurring;
        }
      }
    }
    return total;
  }

  /// Total / fuel / service-and-repair / contract cost for the inclusive
  /// [from]..[to] range. Fuel is whatever [fuelTypeIds] names; everything
  /// else on `fleet.vehicle.log.services` counts as service and repair, the
  /// same split the all-time figures use. Contract logs are a separate slice,
  /// and [PeriodCost.fleet] is the sum of all three.
  Future<PeriodCost> _periodCost(
    String dateField,
    DateTime from,
    DateTime to,
    List<int> fuelTypeIds,
    List<Map<String, dynamic>> contracts, {
    required bool wholeMonth,
  }) async {
    final List logs = await _callKw({
      'model': 'fleet.vehicle.log.services',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          [dateField, '>=', formatDate(from)],
          [dateField, '<=', formatDate(to)],
        ],
        'fields': ['amount', 'service_type_id'],
      },
    });
    num services = 0, fuel = 0;
    for (final log in logs) {
      final amount = (log['amount'] as num?) ?? 0;
      services += amount;
      final type = log['service_type_id'];
      if (type is List && type.isNotEmpty && fuelTypeIds.contains(type[0])) {
        fuel += amount;
      }
    }
    final num contract = _contractCostInRange(
      contracts,
      from,
      to,
      wholeMonth: wholeMonth,
    );
    return PeriodCost(
      fleet: services + contract,
      fuel: fuel,
      service: services - fuel,
      contract: contract,
    );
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

  /// Distinct drivers currently assigned to a vehicle (not every contact).
  Future<int> _countAssignedDrivers() async {
    final List vehicles = await _callKw({
      'model': 'fleet.vehicle',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['driver_id', '!=', false],
        ],
        'fields': ['driver_id'],
      },
    });
    return vehicles
        .map((v) => v['driver_id'])
        .whereType<List>()
        .map((d) => d.first)
        .toSet()
        .length;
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

  /// Sum of `fleet.vehicle.log.contract.amount` over [domain] (all-time when
  /// omitted) — the third slice of the Cost Analysis category breakdown.
  Future<num> _sumContractAmount({List<dynamic> domain = const []}) async {
    final List logs = await _callKw({
      'model': 'fleet.vehicle.log.contract',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': domain,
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
  /// included), oldest first: service logs plus contract costs, priced by
  /// [_contractCostInRange] (one-off and recurring).
  Future<List<MonthlyCostPoint>> _fetchMonthlyCostTrend(
    List<Map<String, dynamic>> contracts,
  ) async {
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

    void addToBucket(dynamic dateStr, dynamic amount) {
      if (dateStr is! String || dateStr.length < 7) return;
      final key = dateStr.substring(0, 7);
      if (!totalsByMonth.containsKey(key)) return;
      totalsByMonth[key] =
          totalsByMonth[key]! + ((amount as num?)?.toDouble() ?? 0.0);
    }

    for (final log in logs) {
      addToBucket(log[dateField], log['amount']);
    }

    for (final key in totalsByMonth.keys.toList()) {
      final parts = key.split('-');
      final monthStart = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
      final monthEnd = DateTime(monthStart.year, monthStart.month + 1, 0);
      totalsByMonth[key] =
          totalsByMonth[key]! +
          _contractCostInRange(
            contracts,
            monthStart,
            monthEnd,
            wholeMonth: true,
          ).toDouble();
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
    BuildContext? context, {
    bool forceRefresh = false,
    bool silent = false,
  }) async {
    if (modelFleetDashboardData != null && !forceRefresh) return;

    if (!silent) {
      isDashboardDataLoading = true;
      safeNotify();
    }

    try {
      final dateField = await OdooSessionManager.fleetServiceDateField();

      final int totalVehicles = await _count('fleet.vehicle', []);

      final int activeDrivers = await _countAssignedDrivers();

      /// Fuel logs share the services model but belong to the Fuel tab, so
      /// they are excluded here and from "Services due" — the Service tab
      /// lists exactly what is counted, with no fuel rows.
      final List<int> fuelTypeIds = await FleetFuelTypes.ids();
      final List<dynamic> nonFuel = fuelTypeIds.isEmpty
          ? []
          : [
              ['service_type_id', 'not in', fuelTypeIds],
            ];

      final int vehiclesInService = await _count(
        'fleet.vehicle.log.services',
        nonFuel,
      );

      final int vehiclesInUse = await _count('fleet.vehicle', [
        ['active', '=', true],
        ['driver_id', '!=', false],
      ]);

      /// Fuel is identified by service-type id, not by name: no stock type is
      /// literally called "Fuel", so the old `['service_type_id.name','=','Fuel']`
      /// matched nothing and this figure was permanently 0. See [FleetFuelTypes].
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

      final now = DateTime.now();
      final contracts = await _fetchContracts();
      final todayCost = await _periodCost(
        dateField,
        now,
        now,
        fuelTypeIds,
        contracts,
        wholeMonth: false,
      );
      final monthCost = await _periodCost(
        dateField,
        DateTime(now.year, now.month, 1),
        DateTime(now.year, now.month + 1, 0),
        fuelTypeIds,
        contracts,
        wholeMonth: true,
      );

      final List<MonthlyCostPoint> monthlyCostTrend =
          await _fetchMonthlyCostTrend(contracts);

      final int contractRenewal = await _count('fleet.vehicle.log.contract', [
        ['state', '=', 'expired'],
      ]);

      final int serviceDues = await _count('fleet.vehicle.log.services', [
        [
          'state',
          'in',
          ['new', 'running'],
        ],
        ...nonFuel,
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
          monthlyFleetCost: monthCost.fleet,
          fuelCost: fuelCost,
          serviceAndRepairCost: serviceAndRepairCost,
          contractCost: contractCost,
          today: todayCost,
          month: monthCost,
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
      if (!silent) isDashboardDataLoading = false;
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
    _writeDebounce?.cancel();
    OdooSessionManager.dataWriteSignal.removeListener(_onDataWritten);
    super.dispose();
    clearDashboard();
  }
}
