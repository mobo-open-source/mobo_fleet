import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/utils/odoo_error_text.dart';
import 'package:mobo_projects/features/dashboard/data_scope.dart';
import 'package:mobo_projects/models/model_activity_contract_log.dart';
import 'package:mobo_projects/models/model_activity_service_log.dart';
import 'package:mobo_projects/models/model_activity_fuel_log.dart';
import 'package:mobo_projects/models/model_activity_odometer_log.dart';
import 'package:mobo_projects/core/services/fleet_capabilities.dart';
import 'package:mobo_projects/core/services/fleet_fuel_types.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';

/// How the fuel logs are grouped.
enum FuelGroupBy {
  none('None', 'No grouping — a plain list'),
  vehicle('Vehicle', 'Group by vehicle'),
  fuelType('Fuel Type', 'Group by fuel type'),
  state('Status', 'Group by log status');

  final String label;
  final String subtitle;
  const FuelGroupBy(this.label, this.subtitle);
}

/// How the odometer logs are grouped.
enum OdometerGroupBy {
  none('None', 'No grouping — a plain list'),
  vehicle('Vehicle', 'Group by vehicle'),
  driver('Driver', 'Group by driver');

  final String label;
  final String subtitle;
  const OdometerGroupBy(this.label, this.subtitle);
}

/// How the service logs are grouped.
enum ServiceGroupBy {
  none('None', 'No grouping — a plain list'),
  vehicle('Vehicle', 'Group by vehicle'),
  serviceType('Service Type', 'Group by service type'),
  state('Status', 'Group by log status');

  final String label;
  final String subtitle;
  const ServiceGroupBy(this.label, this.subtitle);
}

/// How the contracts are grouped.
enum ContractGroupBy {
  none('None', 'No grouping — a plain list'),
  vehicle('Vehicle', 'Group by vehicle'),
  insurer('Insurer', 'Group by insurer'),
  state('Status', 'Group by contract status');

  final String label;
  final String subtitle;
  const ContractGroupBy(this.label, this.subtitle);
}

/// Where one tab of the activity page stands: the page it is on, and how its
/// last load went.
class _LogTab {
  static const int pageSize = 40;

  int page = 0;
  int total = 0;
  bool loading = false;

  /// Whether a load has ended, well or not. Until then the skeleton shows.
  bool settled = false;

  /// Why the last load failed, null when it didn't.
  String? error;

  /// Latest-request-wins token: a slow response for an older search, filter
  /// or page must not overwrite (or switch off the loading state of) a newer
  /// one — and a request made while another is in flight must run, not be
  /// silently dropped.
  int token = 0;

  /// What the rows on screen are: the account, vehicle, search and filters
  /// they were loaded for, their page and the total they are part of.
  String? shownKey;
  int shownPage = 0;
  int shownTotal = 0;

  int get start => page * pageSize + 1;
  int get end => min((page + 1) * pageSize, total);
  bool get hasNext => (page + 1) * pageSize < total;
  bool get hasPrevious => page > 0;

  void backToFirstPage() {
    page = 0;
    total = 0;
  }

  /// Forgets the rows, and any load still running for them.
  void clear() {
    token++;
    backToFirstPage();
    loading = false;
    settled = false;
    error = null;
    shownKey = null;
  }
}

/// Loads, searches and groups the logs of the [ActivityPage].
class ActivityPageProvider extends ChangeNotifier {
  TextEditingController searchActivityText = TextEditingController();

  final Set<String> selectedFuelFilters = {};
  final Set<String> selectedOdometerFilters = {};
  final Set<String> selectedServiceFilters = {};
  final Set<String> selectedContractFilters = {};

  String _searchQuery = "";

  int selectedActivityIndex = 0;

  ModelActivityFuelLog? modelActivityFuelLog;
  ModelActivityOdometerLog? modelActivityOdometerLog;
  ModelActivityServiceLog? modelActivityServiceLog;
  ModelActivityContractLog? modelActivityContractLog;

  final _LogTab _fuelTab = _LogTab();
  final _LogTab _odometerTab = _LogTab();
  final _LogTab _serviceTab = _LogTab();
  final _LogTab _contractTab = _LogTab();

  List<_LogTab> get _tabs => [
    _fuelTab,
    _odometerTab,
    _serviceTab,
    _contractTab,
  ];

  /// Why the last load of a tab failed, ready to show, or null. Rows that are
  /// still listed next to it are from the load before.
  String? get fuelError => _fuelTab.error;
  String? get odometerError => _odometerTab.error;
  String? get serviceError => _serviceTab.error;
  String? get contractError => _contractTab.error;

  /// True only while a pull-to-refresh is running. Then the list stays on
  /// screen under the refresh indicator; every other load (first open,
  /// search, filter, page change, tab switch) shows the shimmer skeleton.
  bool _isPullRefreshing = false;

  bool _showShimmer(_LogTab tab) =>
      (tab.loading || !tab.settled) && !_isPullRefreshing;

  bool get showFuelShimmer => _showShimmer(_fuelTab);
  bool get showOdometerShimmer => _showShimmer(_odometerTab);
  bool get showServiceShimmer => _showShimmer(_serviceTab);
  bool get showContractShimmer => _showShimmer(_contractTab);

  /// Wired to the page's RefreshIndicator.
  Future<void> pullRefresh() async {
    _isPullRefreshing = true;
    try {
      await onRefresh();
    } finally {
      _isPullRefreshing = false;
      notifyListeners();
    }
  }

  int get fuelPageSize => _LogTab.pageSize;
  int get odometerPageSize => _LogTab.pageSize;
  int get servicePageSize => _LogTab.pageSize;
  int get contractPageSize => _LogTab.pageSize;

  int? _vehicleId;

  /// The vehicle whose logs are listed, null for all of them.
  int? get vehicleId => _vehicleId;

  int get fuelTotalCount => _fuelTab.total;
  int get fuelStartIndex => _fuelTab.start;
  int get fuelEndIndex => _fuelTab.end;
  bool get canFuelNext => _fuelTab.hasNext;
  bool get canFuelPrevious => _fuelTab.hasPrevious;

  int get odometerTotalCount => _odometerTab.total;
  int get odometerStartIndex => _odometerTab.start;
  int get odometerEndIndex => _odometerTab.end;
  bool get canOdometerNext => _odometerTab.hasNext;
  bool get canOdometerPrevious => _odometerTab.hasPrevious;

  int get serviceTotalCount => _serviceTab.total;
  int get serviceStartIndex => _serviceTab.start;
  int get serviceEndIndex => _serviceTab.end;
  bool get canServiceNext => _serviceTab.hasNext;
  bool get canServicePrevious => _serviceTab.hasPrevious;

  int get contractTotalCount => _contractTab.total;
  int get contractStartIndex => _contractTab.start;
  int get contractEndIndex => _contractTab.end;
  bool get canContractNext => _contractTab.hasNext;
  bool get canContractPrevious => _contractTab.hasPrevious;

  /// Which field each tab's list is currently grouped by — "None" keeps the
  /// plain flat list; the others split that tab's records into collapsible
  /// sections (see the matching `groupedXxxLogs` getter below).
  FuelGroupBy _fuelGroupBy = FuelGroupBy.none;
  FuelGroupBy get fuelGroupBy => _fuelGroupBy;
  void setFuelGroupBy(FuelGroupBy value) {
    if (_fuelGroupBy == value) return;
    _fuelGroupBy = value;
    notifyListeners();
  }

  OdometerGroupBy _odometerGroupBy = OdometerGroupBy.none;
  OdometerGroupBy get odometerGroupBy => _odometerGroupBy;
  void setOdometerGroupBy(OdometerGroupBy value) {
    if (_odometerGroupBy == value) return;
    _odometerGroupBy = value;
    notifyListeners();
  }

  ServiceGroupBy _serviceGroupBy = ServiceGroupBy.none;
  ServiceGroupBy get serviceGroupBy => _serviceGroupBy;
  void setServiceGroupBy(ServiceGroupBy value) {
    if (_serviceGroupBy == value) return;
    _serviceGroupBy = value;
    notifyListeners();
  }

  ContractGroupBy _contractGroupBy = ContractGroupBy.none;
  ContractGroupBy get contractGroupBy => _contractGroupBy;
  void setContractGroupBy(ContractGroupBy value) {
    if (_contractGroupBy == value) return;
    _contractGroupBy = value;
    notifyListeners();
  }

  String _normalizedOrFallback(String value, String fallback) {
    final trimmed = value.trim();
    return (trimmed.isEmpty ||
            trimmed.toLowerCase() == 'false' ||
            trimmed == '-')
        ? fallback
        : trimmed;
  }

  String _fuelGroupKeyFor(ServiceLog log) {
    switch (_fuelGroupBy) {
      case FuelGroupBy.vehicle:
        return _normalizedOrFallback(log.vehicle, 'Unknown');
      case FuelGroupBy.fuelType:
        return _normalizedOrFallback(log.serviceType, 'Unknown');
      case FuelGroupBy.state:
        return _normalizedOrFallback(log.state, 'Unknown');
      case FuelGroupBy.none:
        return '';
    }
  }

  /// [modelActivityFuelLog]'s records split by [fuelGroupBy], in first-seen
  /// order. Empty (and therefore unused) when [fuelGroupBy] is
  /// [FuelGroupBy.none].
  Map<String, List<ServiceLog>> get groupedFuelLogs {
    if (_fuelGroupBy == FuelGroupBy.none) return const {};
    final Map<String, List<ServiceLog>> grouped = {};
    for (final log in modelActivityFuelLog?.records ?? const <ServiceLog>[]) {
      grouped.putIfAbsent(_fuelGroupKeyFor(log), () => []).add(log);
    }
    return grouped;
  }

  String _odometerGroupKeyFor(OdometerLogItem log) {
    switch (_odometerGroupBy) {
      case OdometerGroupBy.vehicle:
        return _normalizedOrFallback(log.vehicle.name, 'Unknown');
      case OdometerGroupBy.driver:
        return _normalizedOrFallback(log.driver.name, 'Unassigned');
      case OdometerGroupBy.none:
        return '';
    }
  }

  Map<String, List<OdometerLogItem>> get groupedOdometerLogs {
    if (_odometerGroupBy == OdometerGroupBy.none) return const {};
    final Map<String, List<OdometerLogItem>> grouped = {};
    for (final log
        in modelActivityOdometerLog?.records ?? const <OdometerLogItem>[]) {
      grouped.putIfAbsent(_odometerGroupKeyFor(log), () => []).add(log);
    }
    return grouped;
  }

  String _serviceGroupKeyFor(ServiceFuelLogItem log) {
    switch (_serviceGroupBy) {
      case ServiceGroupBy.vehicle:
        return _normalizedOrFallback(log.vehicle.name, 'Unknown');
      case ServiceGroupBy.serviceType:
        return _normalizedOrFallback(log.serviceType.name, 'Unknown');
      case ServiceGroupBy.state:
        return _normalizedOrFallback(log.state, 'Unknown');
      case ServiceGroupBy.none:
        return '';
    }
  }

  Map<String, List<ServiceFuelLogItem>> get groupedServiceLogs {
    if (_serviceGroupBy == ServiceGroupBy.none) return const {};
    final Map<String, List<ServiceFuelLogItem>> grouped = {};
    for (final log
        in modelActivityServiceLog?.records ?? const <ServiceFuelLogItem>[]) {
      grouped.putIfAbsent(_serviceGroupKeyFor(log), () => []).add(log);
    }
    return grouped;
  }

  String _contractGroupKeyFor(VehicleContractItem log) {
    switch (_contractGroupBy) {
      case ContractGroupBy.vehicle:
        return _normalizedOrFallback(log.vehicle.name, 'Unknown');
      case ContractGroupBy.insurer:
        return _normalizedOrFallback(log.insurer.name, 'Unknown');
      case ContractGroupBy.state:
        return _normalizedOrFallback(log.state, 'Unknown');
      case ContractGroupBy.none:
        return '';
    }
  }

  Map<String, List<VehicleContractItem>> get groupedContractLogs {
    if (_contractGroupBy == ContractGroupBy.none) return const {};
    final Map<String, List<VehicleContractItem>> grouped = {};
    for (final log
        in modelActivityContractLog?.records ?? const <VehicleContractItem>[]) {
      grouped.putIfAbsent(_contractGroupKeyFor(log), () => []).add(log);
    }
    return grouped;
  }

  int get activeFuelFilterCount => selectedFuelFilters.length;
  bool isFuelFilterSelected(String filter) =>
      selectedFuelFilters.contains(filter);

  int get activeOdometerFilterCount => selectedOdometerFilters.length;
  bool isOdometerFilterSelected(String filter) =>
      selectedOdometerFilters.contains(filter);

  int get activeServiceFilterCount => selectedServiceFilters.length;
  bool isServiceFilterSelected(String filter) =>
      selectedServiceFilters.contains(filter);

  int get activeContractFilterCount => selectedContractFilters.length;
  bool isContractFilterSelected(String filter) =>
      selectedContractFilters.contains(filter);

  /// Searches the open tab for [value], as the user types.
  void updateSearch(String value) {
    final query = value.trim();
    _searchQuery = query;
    searchActivityText.text = _searchQuery;
    _resetPages();
    notifyListeners();
    onRefresh();
  }

  void _resetPages() {
    for (final tab in _tabs) {
      tab.page = 0;
    }
  }

  /// Limits every tab to one vehicle, or to none with null. The rows of the
  /// vehicle shown before are dropped, so they can't be taken for this one's.
  void setVehicleId(int? id) {
    if (_vehicleId == id) return;
    _vehicleId = id;
    _dropRows();
    notifyListeners();
  }

  void _dropRows() {
    for (final tab in _tabs) {
      tab.clear();
    }
    modelActivityFuelLog = null;
    modelActivityOdometerLog = null;
    modelActivityServiceLog = null;
    modelActivityContractLog = null;
  }

  /// Service-type ids that count as fuel on this database, resolved by id
  /// rather than by (translated, false-positive-prone) name — see
  /// [FleetFuelTypes]. Cached here so the Fuel and Service tabs always
  /// partition the same set of records and can never both show one log.
  List<int> _fuelTypeIds = const [];

  /// Whether any fuel service type is configured. The Fuel tab uses this to
  /// tell the user to configure one instead of showing a bare empty list.
  bool get hasFuelTypesConfigured => _fuelTypeIds.isNotEmpty;

  Future<List<int>> _loadFuelTypeIds() async {
    _fuelTypeIds = await FleetFuelTypes.ids();
    return _fuelTypeIds;
  }

  /// Restricts a query to fuel logs. Only ever called once [_loadFuelTypeIds]
  /// has returned a non-empty set — an empty `in` list is never sent.
  List<List<dynamic>> _fuelTypeDomain(List<int> ids) {
    return [
      ['service_type_id', 'in', ids],
    ];
  }

  /// Excludes fuel logs from the Service tab, so a refuelling record shows up
  /// in exactly one tab. With nothing configured there is nothing to exclude.
  List<List<dynamic>> _nonFuelTypeDomain(List<int> ids) {
    if (ids.isEmpty) return const [];
    return [
      ['service_type_id', 'not in', ids],
    ];
  }

  List<List<dynamic>> _vehicleDomain() {
    if (_vehicleId == null) return [];
    return [
      ['vehicle_id', '=', _vehicleId],
    ];
  }

  /// Fuel logs are `fleet.vehicle.log.services` rows too (split from Service
  /// purely by `service_type_id`), so the same `active` field — and the same
  /// "Archived" filter — applies here unchanged.
  Map<String, List<dynamic>> get fuelFilterDomains => {
    ..._periodFilterDomains,
    "Archived": [
      ["active", "=", false],
    ],
  };

  /// `date` on Odoo 17-19, `date_from` on 20 — the same field the dashboard's
  /// Cost Overview windows on. Set by the fetches, which resolve it anyway;
  /// the default only covers a filter read before the first fetch.
  String _logDateField = 'date';

  /// Names of the period filters. Unlike the other filters of a tab, which
  /// widen the list (OR), a period narrows it (AND) — and "This Month" is a
  /// two-leaf range that an OR would turn into "every record".
  static const String todayFilter = 'Today';
  static const String thisMonthFilter = 'This Month';
  static const String overdueFilter = 'Overdue';

  /// Filters AND-ed with everything else rather than OR-ed with the other
  /// ordinary filters. Overdue is two conditions (not finished + date passed)
  /// that only mean something together.
  static const Set<String> _periodFilterNames = {
    todayFilter,
    thisMonthFilter,
    overdueFilter,
  };

  /// The Cost Overview tiles' two windows, so tapping one lands on exactly
  /// the records that produced its figure.
  Map<String, List<dynamic>> get _periodFilterDomains {
    final now = DateTime.now();
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    return {
      todayFilter: [
        [_logDateField, '>=', day(now)],
        [_logDateField, '<=', day(now)],
      ],
      thisMonthFilter: [
        [_logDateField, '>=', day(DateTime(now.year, now.month, 1))],
        [_logDateField, '<=', day(DateTime(now.year, now.month + 1, 0))],
      ],
    };
  }

  /// Splits [selected] into the OR-ed ordinary filters and the AND-ed period
  /// filters, in that order.
  List<dynamic> _combineFilters(
    Set<String> selected,
    Map<String, List<dynamic>> domains,
  ) {
    final List<List<dynamic>> either = [];
    final List<dynamic> all = [];
    for (final filter in selected) {
      final filterDomain = domains[filter];
      if (filterDomain == null) continue;
      final leaves = filterDomain.map((e) => List<dynamic>.from(e));
      if (_periodFilterNames.contains(filter)) {
        all.addAll(leaves);
      } else {
        either.addAll(leaves);
      }
    }
    return [..._buildDomains(either), ...all];
  }

  /// `fleet.vehicle.odometer` has no `active`/`state` field to filter on —
  /// unlike the other three logs, it was never meant to be archived or move
  /// through a status. `driver_id` is its one nullable field worth filtering
  /// by (readings logged before a driver was assigned to the vehicle).
  final Map<String, List<dynamic>> odometerFilterDomains = {
    "No Driver": [
      ["driver_id", "=", false],
    ],
  };

  Map<String, List<dynamic>> get serviceFilterDomains => {
    ..._periodFilterDomains,

    /// The dashboard's "Services overdue" figure: logs still waiting on work
    /// whose date has already passed.
    overdueFilter: [
      [
        "state",
        "in",
        ["new", "running"],
      ],
      [_logDateField, '<', DateTime.now().toIso8601String().substring(0, 10)],
    ],
    "Archived": [
      ["active", "=", false],
    ],
  };

  final Map<String, List<dynamic>> contractFilterDomains = {
    "In progress": [
      ["state", "=", "open"],
    ],
    "Expired": [
      ["state", "=", "expired"],
    ],
  };

  /// Contract types with this in their name count as insurance. Odoo ships no
  /// such type, so its name is whatever the fleet called it.
  static const String insuranceTypeName = 'insurance';

  /// A getter, not a field: "Insurance Expired" compares against today's
  /// date, which a map built once at construction would pin to launch day.
  Map<String, List<dynamic>> get contractFilterDomains1 => {
    "Insurance Expired": [
      ["cost_subtype_id.name", "ilike", insuranceTypeName],
      [
        "expiration_date",
        "<",
        DateTime.now().toIso8601String().substring(0, 10),
      ],
    ],
    "Archived": [
      ["active", "=", false],
    ],
  };

  /// Lands a tab on exactly the records a dashboard figure counted: every
  /// other filter and the search text are dropped (a leftover one would make
  /// the list disagree with the number that was tapped), then [filter] — if
  /// any — is applied to [tab]. Does not fetch; the page's refresh does.
  void applyDashboardPreset(int tab, String? filter) {
    selectedFuelFilters.clear();
    selectedOdometerFilters.clear();
    selectedServiceFilters.clear();
    selectedContractFilters.clear();
    _searchQuery = '';
    searchActivityText.clear();
    _resetPages();
    if (filter == null) return;
    switch (tab) {
      case 0:
        selectedFuelFilters.add(filter);
        break;
      case 1:
        selectedOdometerFilters.add(filter);
        break;
      case 2:
        selectedServiceFilters.add(filter);
        break;
      case 3:
        selectedContractFilters.add(filter);
        break;
    }
  }

  List<dynamic> _buildDomains(List<List<dynamic>> conditions) {
    if (conditions.isEmpty) return [];
    if (conditions.length == 1) {
      return [conditions.first];
    }
    final List<dynamic> domain = [];
    for (int i = 0; i < conditions.length - 1; i++) {
      domain.add('|');
    }
    for (final condition in conditions) {
      domain.add(condition);
    }
    return domain;
  }

  List<dynamic> _contractFilterDomain() {
    final List<List<dynamic>> orConditions = [];
    final List<List<dynamic>> andConditions = [];
    for (final filter in selectedContractFilters) {
      if (contractFilterDomains.containsKey(filter)) {
        orConditions.addAll(
          contractFilterDomains[filter]!.map((e) => List<dynamic>.from(e)),
        );
      } else if (contractFilterDomains1.containsKey(filter)) {
        andConditions.addAll(
          contractFilterDomains1[filter]!.map((e) => List<dynamic>.from(e)),
        );
      }
    }
    return [...andConditions, ..._buildDomains(orConditions)];
  }

  List<dynamic> _fuelFilterDomain() =>
      _combineFilters(selectedFuelFilters, fuelFilterDomains);

  List<dynamic> _odometerFilterDomain() {
    final List<List<dynamic>> conditions = [];

    for (final filter in selectedOdometerFilters) {
      final filterDomain = odometerFilterDomains[filter];
      if (filterDomain != null) {
        conditions.addAll(filterDomain.map((e) => List<dynamic>.from(e)));
      }
    }
    return _buildDomains(conditions);
  }

  List<dynamic> _serviceFilterDomain() =>
      _combineFilters(selectedServiceFilters, serviceFilterDomains);

  void toggleFuelFilter(String filter) {
    selectedFuelFilters.contains(filter)
        ? selectedFuelFilters.remove(filter)
        : selectedFuelFilters.add(filter);
    notifyListeners();
  }

  void toggleOdometerFilter(String filter) {
    selectedOdometerFilters.contains(filter)
        ? selectedOdometerFilters.remove(filter)
        : selectedOdometerFilters.add(filter);
    notifyListeners();
  }

  void toggleServiceFilter(String filter) {
    selectedServiceFilters.contains(filter)
        ? selectedServiceFilters.remove(filter)
        : selectedServiceFilters.add(filter);
    notifyListeners();
  }

  void toggleContractFilter(String filter) {
    selectedContractFilters.contains(filter)
        ? selectedContractFilters.remove(filter)
        : selectedContractFilters.add(filter);
    notifyListeners();
  }

  /// Shows the tab at [index]. Each tab starts without the search typed for
  /// the one before, and on its first page.
  void setSelectedActivityLog(int index) {
    if (selectedActivityIndex == index) return;
    selectedActivityIndex = index;
    _searchQuery = '';
    searchActivityText.clear();
    _resetPages();
    notifyListeners();
    onRefresh();
  }

  void clearFuelFilters() {
    selectedFuelFilters.clear();
    notifyListeners();
  }

  void clearOdometerFilters() {
    selectedOdometerFilters.clear();
    notifyListeners();
  }

  void clearServiceFilters() {
    selectedServiceFilters.clear();
    notifyListeners();
  }

  void clearContractFilters() {
    selectedContractFilters.clear();
    notifyListeners();
  }

  /// Copies [dateField]'s value onto a `'date'` key on every record, so
  /// [ModelActivityFuelLog]/[ModelActivityServiceLog] — which only ever read
  /// `json['date']` — don't need to know this moved to `date_from` on Odoo
  /// 20. A no-op when the server is old enough that `dateField` already is
  /// `'date'`.
  List<Map<String, dynamic>> _withNormalizedDate(
    List response,
    String dateField,
  ) {
    if (dateField == 'date') return response.cast<Map<String, dynamic>>();
    return response.map((r) {
      final map = Map<String, dynamic>.from(r as Map);
      map['date'] = map[dateField];
      return map;
    }).toList();
  }

  /// Search Domains (Fuel)
  List<dynamic> _fuelSearchDomain() {
    if (_searchQuery.isEmpty) return [];
    return [
      '|',
      '|',
      '|',
      ['purchaser_id.name', 'ilike', _searchQuery],
      ['vehicle_id.name', 'ilike', _searchQuery],
      ['description', 'ilike', _searchQuery],
      ['service_type_id.name', 'ilike', _searchQuery],
    ];
  }

  /// Search Domains (Odometer)
  List<dynamic> _odometerSearchDomain() {
    if (_searchQuery.isEmpty) return [];
    return [
      '|',
      ['driver_id.name', 'ilike', _searchQuery],
      ['vehicle_id.name', 'ilike', _searchQuery],
    ];
  }

  /// Search Domains (Service)
  List<dynamic> _serviceSearchDomain() {
    if (_searchQuery.isEmpty) return [];
    return [
      '|',
      '|',
      '|',
      ['purchaser_id.name', 'ilike', _searchQuery],
      ['vehicle_id.name', 'ilike', _searchQuery],
      ['description', 'ilike', _searchQuery],
      ['service_type_id.name', 'ilike', _searchQuery],
    ];
  }

  /// Search Domains (Contract)
  List<dynamic> _contractSearchDomain() {
    if (_searchQuery.isEmpty) return [];
    return [
      '|',
      '|',
      ['purchaser_id.name', 'ilike', _searchQuery],
      ['vehicle_id.name', 'ilike', _searchQuery],
      ['insurer_id.name', 'ilike', _searchQuery],
    ];
  }

  void resetFuelPagination() => _fuelTab.backToFirstPage();
  void resetOdometerPagination() => _odometerTab.backToFirstPage();
  void resetServicePagination() => _serviceTab.backToFirstPage();
  void resetContractPagination() => _contractTab.backToFirstPage();

  /// Clear and Reload (Fuel)
  Future<void> clearFuelFiltersAndReload() async {
    _searchQuery = '';
    searchActivityText.clear();
    selectedFuelFilters.clear();
    _fuelGroupBy = FuelGroupBy.none;
    _fuelTab.backToFirstPage();
    await fetchFuelLogActivity(resetPage: true);
    notifyListeners();
  }

  /// Clear and Reload (Odometer)
  Future<void> clearOdometerFiltersAndReload() async {
    _searchQuery = '';
    searchActivityText.clear();
    selectedOdometerFilters.clear();
    _odometerGroupBy = OdometerGroupBy.none;
    _odometerTab.backToFirstPage();
    await fetchOdometerActivityDetails(resetPage: true);
    notifyListeners();
  }

  /// Clear and Reload (Service)
  Future<void> clearServiceFiltersAndReload() async {
    _searchQuery = '';
    searchActivityText.clear();
    selectedServiceFilters.clear();
    _serviceGroupBy = ServiceGroupBy.none;
    _serviceTab.backToFirstPage();
    await fetchServiceActivityDetails(resetPage: true);
    notifyListeners();
  }

  /// Clear and Reload (Contract)
  Future<void> clearContractFiltersAndReload() async {
    _searchQuery = '';
    searchActivityText.clear();
    selectedContractFilters.clear();
    _contractGroupBy = ContractGroupBy.none;
    _contractTab.backToFirstPage();
    await fetchContractActivityDetails(resetPage: true);
    notifyListeners();
  }

  /// Loads the page [tab] is on: the number of records matching the domain,
  /// then the rows themselves, handed to [show] together with that number.
  ///
  /// When the load fails, the rows already on screen stay as long as they are
  /// for the same vehicle, search and filters, on the page they belong to.
  /// Otherwise [show] is called with null. Either way [_LogTab.error] says
  /// what went wrong.
  Future<void> _load(
    _LogTab tab, {
    required bool resetPage,
    required Set<String> filters,
    required String model,
    required Future<_LogQuery?> Function() prepare,
    required void Function(List<Map<String, dynamic>>? rows) show,
  }) async {
    if (resetPage) tab.page = 0;
    final token = ++tab.token;
    bool isStale() => token != tab.token;

    final request = [_vehicleId, _searchQuery, ...filters].join('|');
    String? key;
    tab.loading = true;
    notifyListeners();
    try {
      key = '${await currentDataScope()}|$request';
      final query = await prepare();
      if (isStale()) return;

      var total = 0;
      var rows = const <Map<String, dynamic>>[];
      if (query != null) {
        total =
            await OdooSessionManager.callKwWithCompany({
                  'model': model,
                  'method': 'search_count',
                  'args': [query.domain],
                  'kwargs': {},
                })
                as int;
        if (isStale()) return;

        /// Records deleted meanwhile can leave the page behind the last one.
        tab.page = min(tab.page, max(0, (total - 1) ~/ _LogTab.pageSize));

        final response = await OdooSessionManager.callKwWithCompany({
          'model': model,
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': query.domain,
            'limit': _LogTab.pageSize,
            'offset': tab.page * _LogTab.pageSize,
            'order': query.order,
            'fields': query.fields,
          },
        });
        if (isStale()) return;
        rows = List<Map<String, dynamic>>.from(response as List);
      }

      show(rows);
      tab
        ..total = total
        ..shownTotal = total
        ..shownPage = tab.page
        ..shownKey = key
        ..error = null;
    } on AccountChangedException {
      /// The next account starts from the skeleton with a load of its own.
      if (!isStale()) tab.token++;
    } catch (e) {
      if (isStale()) return;
      tab.error = OdooErrorText.message(e);
      if (key != null && tab.shownKey == key) {
        tab
          ..page = tab.shownPage
          ..total = tab.shownTotal;
      } else {
        show(null);
        tab
          ..backToFirstPage()
          ..shownKey = null;
      }
    } finally {
      if (!isStale()) {
        tab
          ..loading = false
          ..settled = true;
        notifyListeners();
      }
    }
  }

  /// Loads the page of fuel logs the Fuel tab is on.
  Future<void> fetchFuelLogActivity({bool resetPage = false}) => _load(
    _fuelTab,
    resetPage: resetPage,
    filters: selectedFuelFilters,
    model: 'fleet.vehicle.log.services',
    prepare: () async {
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final List<int> fuelTypeIds = await _loadFuelTypeIds();
      final dateField = await OdooSessionManager.fleetServiceDateField();
      _logDateField = dateField;

      /// Nothing is configured as fuel on this database, so nothing can match.
      /// Short-circuit rather than sending `('service_type_id', 'in', [])`.
      if (fuelTypeIds.isEmpty) return null;

      return _LogQuery(
        domain: [
          ..._vehicleDomain(),
          ..._fuelSearchDomain(),
          ..._fuelTypeDomain(fuelTypeIds),
          ..._fuelFilterDomain(),
        ],
        order: '$dateField desc, id desc',
        fields: [
          'id',
          dateField,
          'description',
          'service_type_id',
          'vehicle_id',
          'purchaser_id',
          if (hasHrFleet) 'purchaser_employee_id',
          'vendor_id',
          'inv_ref',
          'notes',
          'amount',
          'currency_id',
          'state',
        ],
      );
    },
    show: (rows) => modelActivityFuelLog = rows == null
        ? null
        : ModelActivityFuelLog.fromList(
            _withNormalizedDate(rows, _logDateField),
          ),
  );

  /// Loads the page of readings the Odometer tab is on.
  Future<void> fetchOdometerActivityDetails({bool resetPage = false}) => _load(
    _odometerTab,
    resetPage: resetPage,
    filters: selectedOdometerFilters,
    model: 'fleet.vehicle.odometer',
    prepare: () async {
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      return _LogQuery(
        domain: [
          ..._vehicleDomain(),
          ..._odometerSearchDomain(),
          ..._odometerFilterDomain(),
        ],
        order: 'date desc, id desc',
        fields: [
          'id',
          'name',
          'date',
          'vehicle_id',
          'driver_id',
          if (hasHrFleet) 'driver_employee_id',
          'value',
          'unit',
        ],
      );
    },
    show: (rows) => modelActivityOdometerLog = rows == null
        ? null
        : ModelActivityOdometerLog.fromJson(rows),
  );

  /// Loads the page of service logs the Service tab is on.
  Future<void> fetchServiceActivityDetails({bool resetPage = false}) => _load(
    _serviceTab,
    resetPage: resetPage,
    filters: selectedServiceFilters,
    model: 'fleet.vehicle.log.services',
    prepare: () async {
      /// Fuel logs live in this same model, so the Service tab has to exclude
      /// whatever the Fuel tab claims — otherwise every refuelling record is
      /// counted and listed twice, once per tab.
      final List<int> fuelTypeIds = await _loadFuelTypeIds();
      final dateField = await OdooSessionManager.fleetServiceDateField();
      _logDateField = dateField;

      return _LogQuery(
        domain: [
          ..._vehicleDomain(),
          ..._serviceSearchDomain(),
          ..._serviceFilterDomain(),
          ..._nonFuelTypeDomain(fuelTypeIds),
        ],
        order: '$dateField desc, id desc',
        fields: [
          'id',
          dateField,
          'description',
          'service_type_id',
          'vehicle_id',
          'purchaser_id',
          'vendor_id',
          'amount',
          'currency_id',
          'state',
        ],
      );
    },
    show: (rows) => modelActivityServiceLog = rows == null
        ? null
        : ModelActivityServiceLog.fromJson(
            _withNormalizedDate(rows, _logDateField),
          ),
  );

  /// Loads the page of contracts the Contracts tab is on.
  Future<void> fetchContractActivityDetails({bool resetPage = false}) => _load(
    _contractTab,
    resetPage: resetPage,
    filters: selectedContractFilters,
    model: 'fleet.vehicle.log.contract',
    prepare: () async => _LogQuery(
      domain: [
        ..._vehicleDomain(),
        ..._contractSearchDomain(),
        ..._contractFilterDomain(),
      ],

      /// Odoo's own order, with the id added so that contracts with the same
      /// date keep their place from one page to the next.
      order: 'state desc, expiration_date, id',
      fields: const [
        'id',
        'name',
        'start_date',
        'expiration_date',
        'vehicle_id',
        'insurer_id',
        'purchaser_id',
        'cost_generated',
        'cost_frequency',
        'currency_id',
        'state',
      ],
    ),
    show: (rows) => modelActivityContractLog = rows == null
        ? null
        : ModelActivityContractLog.fromJson(rows),
  );

  Future<void> nextFuelPage() async {
    if (!canFuelNext) return;
    _fuelTab.page++;
    await fetchFuelLogActivity();
  }

  Future<void> previousFuelPage() async {
    if (!canFuelPrevious) return;
    _fuelTab.page--;
    await fetchFuelLogActivity();
  }

  Future<void> nextOdometerPage() async {
    if (!canOdometerNext) return;
    _odometerTab.page++;
    await fetchOdometerActivityDetails();
  }

  Future<void> previousOdometerPage() async {
    if (!canOdometerPrevious) return;
    _odometerTab.page--;
    await fetchOdometerActivityDetails();
  }

  Future<void> nextServicePage() async {
    if (!canServiceNext) return;
    _serviceTab.page++;
    await fetchServiceActivityDetails();
  }

  Future<void> previousServicePage() async {
    if (!canServicePrevious) return;
    _serviceTab.page--;
    await fetchServiceActivityDetails();
  }

  Future<void> nextContractPage() async {
    if (!canContractNext) return;
    _contractTab.page++;
    await fetchContractActivityDetails();
  }

  Future<void> previousContractPage() async {
    if (!canContractPrevious) return;
    _contractTab.page--;
    await fetchContractActivityDetails();
  }

  /// Loads the selected tab again.
  Future<void> onRefresh() async {
    switch (selectedActivityIndex) {
      case 0:
        await fetchFuelLogActivity();
        break;
      case 1:
        await fetchOdometerActivityDetails();
        break;
      case 2:
        await fetchServiceActivityDetails();
        break;
      case 3:
        await fetchContractActivityDetails();
        break;
    }
  }

  /// Hint text in Search
  String get searchHintText {
    switch (selectedActivityIndex) {
      case 0:
        return "Search Fuel Logs";
      case 1:
        return "Search Odometer Logs";
      case 2:
        return "Search Service Logs";
      case 3:
        return "Search Contract Logs";
      default:
        return "Search";
    }
  }

  /// Clear search
  void clearSearch() {
    _searchQuery = "";
    searchActivityText.clear();
    _resetPages();
    notifyListeners();
    onRefresh();
  }

  /// Forgets everything of the account being left.
  void clearOnLogout() {
    _vehicleId = null;
    _dropRows();

    _searchQuery = "";
    searchActivityText.clear();

    selectedFuelFilters.clear();
    selectedOdometerFilters.clear();
    selectedServiceFilters.clear();
    selectedContractFilters.clear();

    _fuelGroupBy = FuelGroupBy.none;
    _odometerGroupBy = OdometerGroupBy.none;
    _serviceGroupBy = ServiceGroupBy.none;
    _contractGroupBy = ContractGroupBy.none;

    selectedActivityIndex = 0;

    notifyListeners();
  }

  @override
  void dispose() {
    searchActivityText.dispose();
    super.dispose();
  }

  @visibleForTesting
  void setFuelTotalCountForTest(int value) {
    _fuelTab.total = value;
  }

  @visibleForTesting
  void setOdometerTotalCountForTest(int value) {
    _odometerTab.total = value;
  }

  @visibleForTesting
  void setServiceTotalCountForTest(int value) {
    _serviceTab.total = value;
  }

  @visibleForTesting
  void setContractTotalCountForTest(int value) {
    _contractTab.total = value;
  }
}

/// What a tab asks Odoo for.
class _LogQuery {
  const _LogQuery({
    required this.domain,
    required this.order,
    required this.fields,
  });

  final List<dynamic> domain;
  final String order;
  final List<String> fields;
}
