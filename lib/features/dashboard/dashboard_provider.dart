import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/services/fleet_fuel_types.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/core/utils/odoo_error_text.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/dashboard/contract_costs.dart';
import 'package:mobo_projects/features/dashboard/data_scope.dart';
import 'package:mobo_projects/features/dashboard/odoo_groups.dart';
import 'package:mobo_projects/models/model_fleet_dashboard_data.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:provider/provider.dart';

/// Loads the figures of the [DashboardPage] and keeps them up to date.
class DashboardProvider extends ChangeNotifier {
  DashboardProvider() {
    OdooSessionManager.dataWriteSignal.addListener(_onDataWritten);
  }

  static const String _services = 'fleet.vehicle.log.services';
  static const String _contracts = 'fleet.vehicle.log.contract';

  /// Odoo's Costs Analysis report (`fleet.vehicle.cost.report`) only counts
  /// logs of active vehicles, and ignores cancelled service logs. Every cost
  /// figure here applies the same scope so the dashboard matches the report.
  static const List<dynamic> _activeVehicle = [
    ['vehicle_id.active', '=', true],
  ];
  static const List<dynamic> _countedServices = [
    ['vehicle_id.active', '=', true],
    ['state', '!=', 'cancelled'],
  ];

  /// How long to wait before each new try after a failed background refresh.
  static const List<Duration> _retryDelays = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 45),
  ];

  /// The figures on screen, null until they are loaded.
  ModelFleetDashboardData? modelFleetDashboardData;
  bool isDashboardDataLoading = false;

  /// Why the last load failed, null when it didn't. The figures from before
  /// may still be there, so the page has to say that they are old.
  String? loadError;

  String userName = "";
  String greetings = "";

  /// The user's picture.
  Uint8List? uint8list;

  /// Cost Overview period toggle: false = this month, true = today.
  bool showTodayCost = false;

  bool _isDisposed = false;

  /// The account and companies the figures on screen belong to.
  String? _shownScope;

  /// Raised by every load and by [clearDashboard], so that an older answer
  /// can't replace a newer one or show up for the next account.
  int _loadToken = 0;
  int _userToken = 0;
  Future<void>? _firstLoad;
  Future<void>? _userLoad;

  Timer? _refreshTimer;
  bool _silentRefreshing = false;
  bool _refreshAgain = false;
  int _failedRefreshes = 0;

  /// Notifies unless the provider is gone, for answers that arrive late.
  void safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  void setShowTodayCost(bool value) {
    if (showTodayCost == value) return;
    showTodayCost = value;
    safeNotify();
  }

  /// A fleet record or partner was just created/changed/deleted somewhere in
  /// the app: re-read the dashboard in the background (no shimmer, the current
  /// figures stay on screen until the new ones arrive). Debounced so a save
  /// that issues several writes triggers one refresh.
  void _onDataWritten() {
    /// Still on the first load: the in-flight read may have started before
    /// this write, so remember to re-read once it lands.
    if (modelFleetDashboardData == null) {
      if (isDashboardDataLoading) _refreshAgain = true;
      return;
    }
    _failedRefreshes = 0;
    _refreshIn(const Duration(milliseconds: 700));
  }

  void _refreshIn(Duration delay) {
    _refreshTimer?.cancel();
    if (_isDisposed) return;
    _refreshTimer = Timer(delay, _silentRefresh);
  }

  Future<void> _silentRefresh() async {
    if (_isDisposed || modelFleetDashboardData == null) return;
    if (_silentRefreshing || isDashboardDataLoading) {
      _refreshAgain = true;
      return;
    }
    _silentRefreshing = true;
    try {
      await fetchDashboardNewData(forceRefresh: true, silent: true);
    } finally {
      _silentRefreshing = false;
      _refreshIfWritten();
    }
  }

  /// Reads the figures again when a record was saved while they were loading.
  void _refreshIfWritten() {
    if (!_refreshAgain || _silentRefreshing) return;
    _refreshAgain = false;
    if (modelFleetDashboardData == null) return;
    _refreshIn(const Duration(milliseconds: 300));
  }

  /// Loads the figures, unless they are there already or [forceRefresh] is
  /// set. A [silent] load leaves the current figures on screen meanwhile.
  ///
  /// Doesn't throw: a failure ends up in [loadError].
  Future<void> fetchDashboardNewData({
    bool forceRefresh = false,
    bool silent = false,
  }) {
    if (forceRefresh) return _load(silent: silent);
    if (modelFleetDashboardData != null) return Future.value();

    final running = _firstLoad;
    if (running != null) return running;
    final load = _load(silent: silent);
    _firstLoad = load;
    return load.whenComplete(() {
      if (identical(_firstLoad, load)) _firstLoad = null;
    });
  }

  Future<void> _load({required bool silent}) async {
    final token = ++_loadToken;
    bool isCurrent() => token == _loadToken && !_isDisposed;

    if (!silent) {
      isDashboardDataLoading = true;
      loadError = null;
      safeNotify();
    }

    try {
      final scope = await currentDataScope();
      if (!isCurrent()) return;
      if (modelFleetDashboardData != null && scope != _shownScope) {
        modelFleetDashboardData = null;
        isDashboardDataLoading = true;
        safeNotify();
      }

      final data = await _fetchFigures();
      if (!isCurrent()) return;
      modelFleetDashboardData = data;
      _shownScope = scope;
      loadError = null;
      _failedRefreshes = 0;
    } on AccountChangedException {
      // The figures of the next account are loaded for themselves.
    } catch (error) {
      if (!isCurrent()) return;
      loadError = OdooErrorText.message(error);
      if (silent && _failedRefreshes < _retryDelays.length) {
        _refreshIn(_retryDelays[_failedRefreshes++]);
      }
    } finally {
      if (isCurrent()) {
        isDashboardDataLoading = false;
        safeNotify();
        _refreshIfWritten();
      }
    }
  }

  Future<ModelFleetDashboardData> _fetchFigures() async {
    final now = DateTime.now();
    final firstOfMonth = DateTime(now.year, now.month, 1);
    final endOfMonth = DateTime(now.year, now.month + 1, 0);
    final firstOfTrend = DateTime(now.year, now.month - 5, 1);
    final dateField = await OdooSessionManager.fleetServiceDateField();

    final totalVehicles = await _count('fleet.vehicle', []);
    final vehiclesInUse = await _count('fleet.vehicle', [
      ['driver_id', '!=', false],
    ]);

    /// The drivers that have a vehicle now, not every contact.
    final drivers = await OdooGroups.read('fleet.vehicle', [
      ['driver_id', '!=', false],
    ], groupBy: 'driver_id');

    /// Fuel logs share the services model but belong to the Fuel tab, so
    /// they are excluded here and from "Services due" — the Service tab
    /// lists exactly what is counted, with no fuel rows.
    final fuelTypeIds = await FleetFuelTypes.ids();
    final nonFuel = <dynamic>[
      if (fuelTypeIds.isNotEmpty) ['service_type_id', 'not in', fuelTypeIds],
    ];
    final vehiclesInService = await _count(_services, nonFuel);

    final companies = await _companiesInOwnCurrency();
    final inCurrency = <dynamic>[
      if (companies != null)
        [
          'company_id',
          'in',
          [...companies, false],
        ],
    ];
    final services = [..._countedServices, ...inCurrency];

    final allTime = await _serviceCost(services, fuelTypeIds);
    final today = await _serviceCost([
      ...services,
      [dateField, '=', _date(now)],
    ], fuelTypeIds);
    final month = await _serviceCost([
      ...services,
      [dateField, '>=', _date(firstOfMonth)],
      [dateField, '<=', _date(endOfMonth)],
    ], fuelTypeIds);
    final servicesByMonth = await OdooGroups.read(
      _services,
      [
        ...services,
        [dateField, '>=', _date(firstOfTrend)],
        [dateField, '<=', _date(endOfMonth)],
      ],
      groupBy: '$dateField:month',
      sumField: 'amount',
    );

    final contracts = await _fetchContracts([
      ..._activeVehicle,
      ...inCurrency,
      '|',
      '&',
      ['date', '>=', _date(firstOfTrend)],
      ['date', '<=', _date(endOfMonth)],
      '&',
      ['start_date', '<=', _date(endOfMonth)],
      ['expiration_date', '>=', _date(firstOfTrend)],
    ]);
    final monthCost = _periodCost(
      month,
      ContractCosts.inPeriod(
        contracts,
        firstOfMonth,
        endOfMonth,
        wholeMonth: true,
      ),
    );

    final contractRenewal = await _count(_contracts, [
      ['state', '=', 'expired'],
    ]);
    final serviceDues = await _count(_services, [
      [
        'state',
        'in',
        ['new', 'running'],
      ],
      [dateField, '<', _date(now)],
      ...nonFuel,
    ]);
    final insuranceExpiry = await _count(_contracts, [
      ['cost_subtype_id.name', 'ilike', ActivityPageProvider.insuranceTypeName],
      ['expiration_date', '<', _date(now)],
    ]);

    return ModelFleetDashboardData(
      quickStats: QuickStats(
        totalVehicles: totalVehicles,
        activeDrivers: drivers.length,
        vehiclesInService: vehiclesInService,
        vehiclesInUse: vehiclesInUse,
      ),
      costOverview: CostOverview(
        monthlyFleetCost: monthCost.fleet,
        fuelCost: allTime.fuel,
        serviceAndRepairCost: allTime.service,
        contractCost: await _contractCostAllTime(inCurrency, endOfMonth),
        today: _periodCost(
          today,
          ContractCosts.inPeriod(contracts, now, now, wholeMonth: false),
        ),
        month: monthCost,
        skipsCompanies: companies != null,
      ),
      upcoming: Upcoming(
        contractRenewal: contractRenewal,
        serviceDues: serviceDues,
        insuranceExpiry: insuranceExpiry,
      ),
      monthlyCostTrend: _costTrend(firstOfTrend, servicesByMonth, contracts),
    );
  }

  /// The selected companies that keep their books in the active company's
  /// currency, or null when all of them do. Amounts in different currencies
  /// can't be added up.
  Future<List<int>?> _companiesInOwnCurrency() async {
    final active = await OdooSessionManager.getSelectedCompanyId();
    final selected = OdooSessionManager.orderedAllowedCompanyIds(
      active,
      await OdooSessionManager.getSelectedAllowedCompanyIds(),
    );
    if (selected.length < 2) return null;

    final List<dynamic> rows = await _callKw({
      'model': 'res.company',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['id', 'in', selected],
        ],
        'fields': ['currency_id'],
      },
    });
    final currencies = {
      for (final row in rows)
        if (row['currency_id'] case [final int currency, ...])
          row['id'] as int: currency,
    };
    final own = currencies[active];
    if (own == null) return null;
    final same = [
      for (final id in selected)
        if (currencies[id] == own) id,
    ];
    return same.length == selected.length ? null : same;
  }

  /// What the logs matching [domain] cost. Fuel is whatever [fuelTypeIds]
  /// names; everything else counts as service and repair.
  Future<({num fuel, num service})> _serviceCost(
    List<dynamic> domain,
    List<int> fuelTypeIds,
  ) async {
    final byType = await OdooGroups.read(
      _services,
      domain,
      groupBy: 'service_type_id',
      sumField: 'amount',
    );
    num fuel = 0, service = 0;
    for (final type in byType) {
      if (fuelTypeIds.contains(type.key)) {
        fuel += type.sum;
      } else {
        service += type.sum;
      }
    }
    return (fuel: fuel, service: service);
  }

  PeriodCost _periodCost(({num fuel, num service}) logs, num contract) =>
      PeriodCost(
        fleet: logs.fuel + logs.service + contract,
        fuel: logs.fuel,
        service: logs.service,
        contract: contract,
      );

  Future<List<Map<String, dynamic>>> _fetchContracts(
    List<dynamic> domain,
  ) async {
    final List<dynamic> rows = await _callKw({
      'model': _contracts,
      'method': 'search_read',
      'args': [],
      'kwargs': {'domain': domain, 'fields': ContractCosts.fields},
    });
    return rows.cast<Map<String, dynamic>>();
  }

  /// What contracts cost so far: the total of Odoo's Costs Analysis report, or
  /// the same sum worked out up to [until] for a user who may not read it
  /// (only fleet administrators may).
  Future<num> _contractCostAllTime(
    List<dynamic> inCurrency,
    DateTime until,
  ) async {
    try {
      return await OdooGroups.sum('fleet.vehicle.cost.report', [
        ['cost_type', '=', 'contract'],
        ...inCurrency,
      ], 'cost');
    } on OdooSessionExpiredException {
      rethrow;
    } on OdooException {
      final domain = [..._activeVehicle, ...inCurrency];
      final oneOff = await OdooGroups.sum(_contracts, [
        ...domain,
        ['date', '<=', _date(until)],
      ], 'amount');
      final recurring = await _fetchContracts([
        ...domain,
        [
          'cost_frequency',
          'in',
          ['daily', 'monthly', 'yearly'],
        ],
        ['cost_generated', '!=', 0],
        ['start_date', '<=', _date(until)],
      ]);
      return oneOff + ContractCosts.recurringUntil(recurring, until);
    }
  }

  /// The cost of each of the 6 months from [first] on, oldest first: service
  /// logs plus contracts.
  List<MonthlyCostPoint> _costTrend(
    DateTime first,
    List<OdooGroup> servicesByMonth,
    List<Map<String, dynamic>> contracts,
  ) {
    const names = [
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
    return List.generate(6, (i) {
      final month = DateTime(first.year, first.month + i, 1);
      final services = servicesByMonth
          .where((group) => group.key == _date(month))
          .fold<num>(0, (total, group) => total + group.sum);
      final contract = ContractCosts.inPeriod(
        contracts,
        month,
        DateTime(month.year, month.month + 1, 0),
        wholeMonth: true,
      );
      return MonthlyCostPoint(
        monthLabel: names[month.month - 1],
        amount: (services + contract).toDouble(),
      );
    });
  }

  /// [day] the way Odoo writes dates.
  static String _date(DateTime day) =>
      "${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}";

  Future<dynamic> _callKw(Map<String, dynamic> params) =>
      OdooSessionManager.callKwWithCompany(params);

  Future<int> _count(String model, List<dynamic> domain) async =>
      await _callKw({
        'model': model,
        'method': 'search_count',
        'args': [domain],
        'kwargs': {},
      });

  void _setGreetings() {
    final hour = DateTime.now().hour;
    greetings = hour < 12
        ? "Morning"
        : hour < 18
        ? "Afternoon"
        : "Evening";
  }

  /// Loads the name and picture of the greeting. Without an answer the name
  /// from the sign-in is used.
  Future<void> loadUser() {
    final running = _userLoad;
    if (running != null) return running;
    final load = _fetchUser();
    _userLoad = load;
    return load.whenComplete(() {
      if (identical(_userLoad, load)) _userLoad = null;
    });
  }

  Future<void> _fetchUser() async {
    final token = ++_userToken;
    bool isCurrent() => token == _userToken && !_isDisposed;

    final session = await OdooSessionManager.getCurrentSession();
    if (session == null || !isCurrent()) return;
    try {
      final List<dynamic> users = await _callKw({
        'model': 'res.users',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['id', '=', session.userId],
          ],
          'fields': ['name', 'image_1920'],
        },
      });
      if (!isCurrent()) return;
      final user = users.isEmpty ? null : users.first as Map;
      final name = user?['name'];
      final image = user?['image_1920'];
      if (name is String) userName = name;
      uint8list = image is String && image.isNotEmpty
          ? base64Decode(image)
          : null;
    } on AccountChangedException {
      return;
    } catch (_) {
      // Only the greeting: the figures report a lost connection themselves.
    }
    if (!isCurrent()) return;
    if (userName.isEmpty) {
      final known = session.odooSession.userName;
      userName = known.isEmpty ? session.userLogin : known;
    }
    _setGreetings();
    safeNotify();
  }

  /// Checks the user's rights again and reloads everything on the dashboard.
  Future<void> refreshDashboard(BuildContext context) async {
    final fleetPerm = context.read<FleetPermissionProvider>();
    await fleetPerm.refreshFleetPermission();
    if (!fleetPerm.canAccessFleet) {
      clearDashboard();
      return;
    }
    await fetchDashboardNewData(forceRefresh: true);
    await loadUser();
  }

  /// Forgets everything on screen and every answer still on its way.
  ///
  /// The name must end up empty: the greeting card shimmers until there is
  /// one, instead of showing "Good !" while the next account's is loading.
  void clearDashboard() {
    _loadToken++;
    _userToken++;
    _firstLoad = null;
    _userLoad = null;
    _refreshTimer?.cancel();
    _refreshAgain = false;
    _failedRefreshes = 0;
    _shownScope = null;
    modelFleetDashboardData = null;
    loadError = null;
    isDashboardDataLoading = false;
    userName = "";
    uint8list = null;
    greetings = "";
    safeNotify();
  }

  /// Also runs on every account switch, not just a real sign-out.
  void clearOnLogout() => clearDashboard();

  @override
  void dispose() {
    _isDisposed = true;
    _refreshTimer?.cancel();
    OdooSessionManager.dataWriteSignal.removeListener(_onDataWritten);
    super.dispose();
  }
}
