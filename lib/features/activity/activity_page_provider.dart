import 'package:flutter/cupertino.dart';
import 'package:mobo_projects/models/model_activity_contract_log.dart';
import 'package:mobo_projects/models/model_activity_service_log.dart';
import 'package:mobo_projects/models/model_activity_fuel_log.dart';
import 'package:mobo_projects/models/model_activity_odometer_log.dart';
import 'package:mobo_projects/core/services/fleet_capabilities.dart';
import 'package:mobo_projects/core/services/fleet_fuel_types.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'dart:typed_data';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

enum FuelGroupBy {
  none('None', 'No grouping — a plain list'),
  vehicle('Vehicle', 'Group by vehicle'),
  fuelType('Fuel Type', 'Group by fuel type'),
  state('Status', 'Group by log status');

  final String label;
  final String subtitle;
  const FuelGroupBy(this.label, this.subtitle);
}

enum OdometerGroupBy {
  none('None', 'No grouping — a plain list'),
  vehicle('Vehicle', 'Group by vehicle'),
  driver('Driver', 'Group by driver');

  final String label;
  final String subtitle;
  const OdometerGroupBy(this.label, this.subtitle);
}

enum ServiceGroupBy {
  none('None', 'No grouping — a plain list'),
  vehicle('Vehicle', 'Group by vehicle'),
  serviceType('Service Type', 'Group by service type'),
  state('Status', 'Group by log status');

  final String label;
  final String subtitle;
  const ServiceGroupBy(this.label, this.subtitle);
}

enum ContractGroupBy {
  none('None', 'No grouping — a plain list'),
  vehicle('Vehicle', 'Group by vehicle'),
  insurer('Insurer', 'Group by insurer'),
  state('Status', 'Group by contract status');

  final String label;
  final String subtitle;
  const ContractGroupBy(this.label, this.subtitle);
}

class ActivityPageProvider extends ChangeNotifier {
  TextEditingController searchActivityText = TextEditingController();

  final Set<String> selectedFuelFilters = {};
  final Set<String> selectedOdometerFilters = {};
  final Set<String> selectedServiceFilters = {};
  final Set<String> selectedContractFilters = {};

  String _searchQuery = "";
  String userName = "";

  int selectedActivityIndex = 0;

  Uint8List? uint8list;
  ModelActivityFuelLog? modelActivityFuelLog;
  ModelActivityOdometerLog? modelActivityOdometerLog;
  ModelActivityServiceLog? modelActivityServiceLog;
  ModelActivityContractLog? modelActivityContractLog;

  bool isServiceInitialLoad = true;
  bool isContractInitialLoad = true;
  bool isFuelDataLoading = true;
  bool isOdometerDataLoading = false;
  bool isServiceDataLoading = false;
  bool isContractDataLoading = false;
  bool isOdometerInitialLoad = true;

  /// Latest-request-wins tokens, one per tab: a slow response for an older
  /// search/filter/page must not overwrite (or switch off the loading state
  /// of) a newer one — and a request made while another is in flight must
  /// run, not be silently dropped.
  int _fuelToken = 0;
  int _odometerToken = 0;
  int _serviceToken = 0;
  int _contractToken = 0;

  /// True only while a pull-to-refresh is running. Then the list stays on
  /// screen under the refresh indicator; every other load (first open,
  /// search, filter, page change, tab switch) shows the shimmer skeleton.
  bool _isPullRefreshing = false;

  bool get showFuelShimmer => isFuelDataLoading && !_isPullRefreshing;
  bool get showOdometerShimmer =>
      (isOdometerDataLoading ||
          (isOdometerInitialLoad && modelActivityOdometerLog == null)) &&
      !_isPullRefreshing;
  bool get showServiceShimmer =>
      (isServiceDataLoading ||
          (isServiceInitialLoad && modelActivityServiceLog == null)) &&
      !_isPullRefreshing;
  bool get showContractShimmer =>
      (isContractDataLoading ||
          (isContractInitialLoad && modelActivityContractLog == null)) &&
      !_isPullRefreshing;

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

  ///Pagination length
  static const int _fuelPageSize = 40;
  static const int _odometerPageSize = 40;
  static const int _servicePageSize = 40;
  static const int _contractPageSize = 40;

  int get fuelPageSize => _fuelPageSize;
  int get odometerPageSize => _odometerPageSize;
  int get servicePageSize => _servicePageSize;
  int get contractPageSize => _contractPageSize;

  bool _hasInitialized = false;
  bool get hasInitialized => _hasInitialized;

  int? _vehicleId;
  int? get vehicleId => _vehicleId;

  ///Total Count Initialize
  int _fuelTotalCount = 0;
  int get fuelTotalCount => _fuelTotalCount;

  int _odometerTotalCount = 0;
  int get odometerTotalCount => _odometerTotalCount;

  int _serviceTotalCount = 0;
  int get serviceTotalCount => _serviceTotalCount;

  int _contractTotalCount = 0;
  int get contractTotalCount => _contractTotalCount;

  ///Pagination current indexing -  Fuel Page

  int _fuelCurrentPage = 0;
  int get fuelStartIndex => (_fuelCurrentPage * _fuelPageSize) + 1;
  int get fuelEndIndex {
    final end = (_fuelCurrentPage + 1) * _fuelPageSize;
    return end > _fuelTotalCount ? _fuelTotalCount : end;
  }

  bool get canFuelNext =>
      (_fuelCurrentPage + 1) * _fuelPageSize < _fuelTotalCount;
  bool get canFuelPrevious => _fuelCurrentPage > 0;

  ///Pagination current indexing -  Odometer Page

  int _odometerCurrentPage = 0;
  int get odometerStartIndex => (_odometerCurrentPage * _odometerPageSize) + 1;
  int get odometerEndIndex {
    final end = (_odometerCurrentPage + 1) * _odometerPageSize;
    return end > _odometerTotalCount ? _odometerTotalCount : end;
  }

  bool get canOdometerNext =>
      (_odometerCurrentPage + 1) * _odometerPageSize < _odometerTotalCount;
  bool get canOdometerPrevious => _odometerCurrentPage > 0;

  ///Pagination current indexing -  Service Page

  int _serviceCurrentPage = 0;
  int get serviceStartIndex => (_serviceCurrentPage * _servicePageSize) + 1;
  int get serviceEndIndex {
    final end = (_serviceCurrentPage + 1) * _servicePageSize;
    return end > _serviceTotalCount ? _serviceTotalCount : end;
  }

  bool get canServiceNext =>
      (_serviceCurrentPage + 1) * _servicePageSize < _serviceTotalCount;
  bool get canServicePrevious => _serviceCurrentPage > 0;

  ///Pagination current indexing -  Contract Page

  int _contractCurrentPage = 0;
  int get contractStartIndex => (_contractCurrentPage * _contractPageSize) + 1;
  int get contractEndIndex {
    final end = (_contractCurrentPage + 1) * _contractPageSize;
    return end > _contractTotalCount ? _contractTotalCount : end;
  }

  bool get canContractNext =>
      (_contractCurrentPage + 1) * _contractPageSize < _contractTotalCount;
  bool get canContractPrevious => _contractCurrentPage > 0;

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

  /// Filter Length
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

  /// Update Search
  void updateSearch(String value) {
    final query = value.trim();
    _searchQuery = query;
    searchActivityText.text = _searchQuery;
    _resetPages();
    notifyListeners();
    onRefresh();
  }

  ///Reset Pages
  void _resetPages() {
    _fuelCurrentPage = 0;
    _odometerCurrentPage = 0;
    _serviceCurrentPage = 0;
    _contractCurrentPage = 0;
  }

  void markInitialized() {
    _hasInitialized = true;
  }

  void setVehicleId(int? id) {
    _vehicleId = id;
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
  final Map<String, List<dynamic>> fuelFilterDomains = {
    "Archived": [
      ["active", "=", false],
    ],
  };

  /// `fleet.vehicle.odometer` has no `active`/`state` field to filter on —
  /// unlike the other three logs, it was never meant to be archived or move
  /// through a status. `driver_id` is its one nullable field worth filtering
  /// by (readings logged before a driver was assigned to the vehicle).
  final Map<String, List<dynamic>> odometerFilterDomains = {
    "No Driver": [
      ["driver_id", "=", false],
    ],
  };

  Map<String, List<dynamic>> serviceFilterDomains = {
    /// The dashboard's "Services due" figure: logs still waiting on work.
    "Due": [
      [
        "state",
        "in",
        ["new", "running"],
      ],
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

  /// A getter, not a field: "Insurance Expired" compares against today's
  /// date, which a map built once at construction would pin to launch day.
  Map<String, List<dynamic>> get contractFilterDomains1 => {
    "Insurance Expired": [
      ["cost_subtype_id.name", "=", "Insurance"],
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

  /// Contracts Filter Domain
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

  /// Fuel Filter Domain
  List<dynamic> _fuelFilterDomain() {
    final List<List<dynamic>> conditions = [];

    for (final filter in selectedFuelFilters) {
      final filterDomain = fuelFilterDomains[filter];
      if (filterDomain != null) {
        conditions.addAll(filterDomain.map((e) => List<dynamic>.from(e)));
      }
    }
    return _buildDomains(conditions);
  }

  /// Odometer Filter Domain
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

  /// Service Filter Domain
  List<dynamic> _serviceFilterDomain() {
    final List<List<dynamic>> conditions = [];

    for (final filter in selectedServiceFilters) {
      final filterDomain = serviceFilterDomains[filter];
      if (filterDomain != null) {
        conditions.addAll(filterDomain.map((e) => List<dynamic>.from(e)));
      }
    }
    return _buildDomains(conditions);
  }

  /// Toggle filter Fuel
  void toggleFuelFilter(String filter) {
    selectedFuelFilters.contains(filter)
        ? selectedFuelFilters.remove(filter)
        : selectedFuelFilters.add(filter);
    notifyListeners();
  }

  /// Toggle filter Odometer
  void toggleOdometerFilter(String filter) {
    selectedOdometerFilters.contains(filter)
        ? selectedOdometerFilters.remove(filter)
        : selectedOdometerFilters.add(filter);
    notifyListeners();
  }

  /// Toggle filter Service
  void toggleServiceFilter(String filter) {
    selectedServiceFilters.contains(filter)
        ? selectedServiceFilters.remove(filter)
        : selectedServiceFilters.add(filter);
    notifyListeners();
  }

  /// Toggle filter Contract
  void toggleContractFilter(String filter) {
    selectedContractFilters.contains(filter)
        ? selectedContractFilters.remove(filter)
        : selectedContractFilters.add(filter);
    notifyListeners();
  }

  Future<void> fetchUserDetails() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? dbName = prefs.getString('database');
      final String? serverUrl = prefs.getString('serverUrl');
      final String? email = prefs.getString('email');
      final String? password = prefs.getString('password');
      final int? id = prefs.getInt('sessionUserId');
      if ([dbName, serverUrl, email, password, id].contains(null)) return;

      final odooClient = await OdooSessionManager.callKwWithCompany;

      final List<dynamic> users = await odooClient({
        'model': 'res.users',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['id', '=', id],
          ],
          'fields': ['name', 'image_1920'],
        },
      });

      if (users.isNotEmpty) {
        final user = users.first;
        userName = user['name'] ?? "-";

        final String? imageBase64 = user['image_1920'];
        if (imageBase64 != null && imageBase64.isNotEmpty) {
          try {
            uint8list = base64Decode(imageBase64);
          } catch (_) {
            uint8list = null;
          }
        } else {
          uint8list = null;
        }

        notifyListeners();
      }
    } catch (e) {}
  }

  void setSelectedActivityLog(int index) {
    if (selectedActivityIndex == index) return;
    selectedActivityIndex = index;
    searchActivityText.clear();
    _odometerCurrentPage = 0;
    notifyListeners();
    onRefresh();
  }

  /// Clear Filters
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

  /// Pagination reset (Fuel)
  void resetFuelPagination() {
    _fuelCurrentPage = 0;
    _fuelTotalCount = 0;
  }

  /// Pagination reset (Odometer)
  void resetOdometerPagination() {
    _odometerCurrentPage = 0;
    _odometerTotalCount = 0;
  }

  /// Pagination reset (Service)
  void resetServicePagination() {
    _serviceCurrentPage = 0;
    _serviceTotalCount = 0;
  }

  /// Pagination reset (Contract)
  void resetContractPagination() {
    _contractCurrentPage = 0;
    _contractTotalCount = 0;
  }

  /// Clear and Reload (Fuel)
  Future<void> clearFuelFiltersAndReload() async {
    selectedFuelFilters.clear();
    _fuelCurrentPage = 0;
    _fuelTotalCount = 0;
    await fetchFuelLogActivity(resetPage: true);
    notifyListeners();
  }

  /// Clear and Reload (Odometer)
  Future<void> clearOdometerFiltersAndReload() async {
    selectedOdometerFilters.clear();
    _odometerCurrentPage = 0;
    _odometerTotalCount = 0;
    await fetchOdometerActivityDetails(resetPage: true);
    notifyListeners();
  }

  /// Clear and Reload (Service)
  Future<void> clearServiceFiltersAndReload() async {
    selectedServiceFilters.clear();
    _serviceCurrentPage = 0;
    _serviceTotalCount = 0;
    await fetchServiceActivityDetails(resetPage: true);
    notifyListeners();
  }

  /// Clear and Reload (Contract)
  Future<void> clearContractFiltersAndReload() async {
    selectedContractFilters.clear();
    _contractCurrentPage = 0;
    _contractTotalCount = 0;
    await fetchContractActivityDetails(resetPage: true);
    notifyListeners();
  }

  /// Fetch Fuel Activity Details
  Future<void> fetchFuelLogActivity({bool resetPage = false}) async {
    if (resetPage) _fuelCurrentPage = 0;
    final token = ++_fuelToken;
    try {
      isFuelDataLoading = true;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final List<int> fuelTypeIds = await _loadFuelTypeIds();
      final dateField = await OdooSessionManager.fleetServiceDateField();

      /// Nothing is configured as fuel on this database, so nothing can match.
      /// Short-circuit rather than sending `('service_type_id', 'in', [])`.
      if (fuelTypeIds.isEmpty) {
        if (token != _fuelToken) return;
        _fuelTotalCount = 0;
        modelActivityFuelLog = ModelActivityFuelLog.fromList(const []);
        return;
      }

      final count = await odooClient({
        'model': 'fleet.vehicle.log.services',
        'method': 'search_count',
        'args': [
          [
            ..._vehicleDomain(),
            ..._fuelSearchDomain(),
            ..._fuelTypeDomain(fuelTypeIds),
            ..._fuelFilterDomain(),
          ],
        ],
      });

      if (token != _fuelToken) return;
      _fuelTotalCount = count as int;

      final offset = _fuelCurrentPage * _fuelPageSize;

      final response = await odooClient({
        'model': 'fleet.vehicle.log.services',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ..._vehicleDomain(),
            ..._fuelSearchDomain(),
            ..._fuelTypeDomain(fuelTypeIds),
            ..._fuelFilterDomain(),
          ],

          'limit': _fuelPageSize,
          'offset': offset,
          'fields': [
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
        },
      });

      if (token != _fuelToken) return;
      modelActivityFuelLog = ModelActivityFuelLog.fromList(
        _withNormalizedDate(response, dateField),
      );
    } catch (e) {
    } finally {
      if (token == _fuelToken) {
        isFuelDataLoading = false;
        notifyListeners();
      }
    }
  }

  /// Fetch Odometer Activity Details
  Future<void> fetchOdometerActivityDetails({bool resetPage = false}) async {
    if (resetPage) _odometerCurrentPage = 0;
    final token = ++_odometerToken;

    try {
      isOdometerDataLoading = true;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();

      final count = await odooClient({
        'model': 'fleet.vehicle.odometer',
        'method': 'search_count',
        'args': [
          [
            ..._vehicleDomain(),
            ..._odometerSearchDomain(),
            ..._odometerFilterDomain(),
          ],
        ],
        'kwargs': {},
      });

      if (token != _odometerToken) return;
      _odometerTotalCount = count as int;

      final offset = _odometerCurrentPage * _odometerPageSize;

      final response = await odooClient({
        'model': 'fleet.vehicle.odometer',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ..._vehicleDomain(),
            ..._odometerSearchDomain(),
            ..._odometerFilterDomain(),
          ],
          'limit': _odometerPageSize,
          'offset': offset,
          'fields': [
            'id',
            'name',
            'date',
            'vehicle_id',
            'driver_id',
            if (hasHrFleet) 'driver_employee_id',
            'value',
            'unit',
          ],
        },
      });

      if (token != _odometerToken) return;
      modelActivityOdometerLog = ModelActivityOdometerLog.fromJson(response);
    } catch (e) {
      /// Keep whatever is on screen; the loading state still clears below.
    } finally {
      if (token == _odometerToken) {
        isOdometerInitialLoad = false;
        isOdometerDataLoading = false;
        notifyListeners();
      }
    }
  }

  /// Fetch Service Activity Details
  Future<void> fetchServiceActivityDetails({bool resetPage = false}) async {
    if (resetPage) _serviceCurrentPage = 0;
    final token = ++_serviceToken;
    try {
      isServiceDataLoading = true;
      notifyListeners();
      final odooClient = await OdooSessionManager.callKwWithCompany;

      /// Fuel logs live in this same model, so the Service tab has to exclude
      /// whatever the Fuel tab claims — otherwise every refuelling record is
      /// counted and listed twice, once per tab.
      final List<int> fuelTypeIds = await _loadFuelTypeIds();
      final dateField = await OdooSessionManager.fleetServiceDateField();

      final count = await odooClient({
        'model': 'fleet.vehicle.log.services',
        'method': 'search_count',
        'args': [
          [
            ..._vehicleDomain(),
            ..._serviceSearchDomain(),
            ..._serviceFilterDomain(),
            ..._nonFuelTypeDomain(fuelTypeIds),
          ],
        ],
        'kwargs': {},
      });
      if (token != _serviceToken) return;
      _serviceTotalCount = count as int;
      final offset = _serviceCurrentPage * _servicePageSize;
      final response = await odooClient({
        'model': 'fleet.vehicle.log.services',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ..._vehicleDomain(),
            ..._serviceSearchDomain(),
            ..._serviceFilterDomain(),
            ..._nonFuelTypeDomain(fuelTypeIds),
          ],
          'limit': _servicePageSize,
          'offset': offset,
          'fields': [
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
        },
      });

      if (token != _serviceToken) return;
      modelActivityServiceLog = ModelActivityServiceLog.fromJson(
        _withNormalizedDate(response, dateField),
      );
    } catch (e) {
      /// Keep whatever is on screen; the loading state still clears below.
    } finally {
      if (token == _serviceToken) {
        isServiceInitialLoad = false;
        isServiceDataLoading = false;
        notifyListeners();
      }
    }
  }

  /// Fetch Contracts Activity Details
  Future<void> fetchContractActivityDetails({bool resetPage = false}) async {
    if (resetPage) _contractCurrentPage = 0;
    final token = ++_contractToken;
    try {
      isContractDataLoading = true;
      notifyListeners();
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final count = await odooClient({
        'model': 'fleet.vehicle.log.contract',
        'method': 'search_count',
        'args': [
          [
            ..._vehicleDomain(),
            ..._contractSearchDomain(),
            ..._contractFilterDomain(),
          ],
        ],
        'kwargs': {},
      });
      if (token != _contractToken) return;
      _contractTotalCount = count as int;
      final offset = _contractCurrentPage * _contractPageSize;
      final response = await odooClient({
        'model': 'fleet.vehicle.log.contract',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ..._vehicleDomain(),
            ..._contractSearchDomain(),
            ..._contractFilterDomain(),
          ],
          'limit': _contractPageSize,
          'offset': offset,
          'fields': [
            'id',
            'name',
            'start_date',
            'expiration_date',
            'vehicle_id',
            'insurer_id',
            'purchaser_id',
            'cost_generated',
            'currency_id',
            'state',
          ],
        },
      });
      if (token != _contractToken) return;
      modelActivityContractLog = ModelActivityContractLog.fromJson(response);
    } catch (e) {
      /// Keep whatever is on screen; the loading state still clears below.
    } finally {
      if (token == _contractToken) {
        isContractInitialLoad = false;
        isContractDataLoading = false;
        notifyListeners();
      }
    }
  }

  /// Next & previous of pagination (Fuel)
  Future<void> nextFuelPage() async {
    if (!canFuelNext) return;
    _fuelCurrentPage++;
    await fetchFuelLogActivity();
  }

  Future<void> previousFuelPage() async {
    if (!canFuelPrevious) return;
    _fuelCurrentPage--;
    await fetchFuelLogActivity();
  }

  /// Next & previous of pagination (Odometer)
  Future<void> nextOdometerPage() async {
    if (!canOdometerNext) return;
    _odometerCurrentPage++;
    await fetchOdometerActivityDetails();
  }

  Future<void> previousOdometerPage() async {
    if (!canOdometerPrevious) return;
    _odometerCurrentPage--;
    await fetchOdometerActivityDetails();
  }

  /// Next & previous of pagination (Services)
  Future<void> nextServicePage() async {
    if (!canServiceNext) return;
    _serviceCurrentPage++;
    await fetchServiceActivityDetails();
  }

  Future<void> previousServicePage() async {
    if (!canServicePrevious) return;
    _serviceCurrentPage--;
    await fetchServiceActivityDetails();
  }

  /// Next & previous of pagination (Contracts)
  Future<void> nextContractPage() async {
    if (!canContractNext) return;
    _contractCurrentPage++;
    await fetchContractActivityDetails();
  }

  Future<void> previousContractPage() async {
    if (!canContractPrevious) return;
    _contractCurrentPage--;
    await fetchContractActivityDetails();
  }

  /// Refresh setting according to index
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

  /// Clear while Logout
  void clearOnLogout() {
    userName = "-";
    uint8list = null;
    _vehicleId = null;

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
    _hasInitialized = false;
    isOdometerInitialLoad = true;

    _fuelCurrentPage = 0;
    _fuelTotalCount = 0;

    _odometerCurrentPage = 0;
    _odometerTotalCount = 0;

    resetServicePagination();
    resetContractPagination();

    modelActivityFuelLog = null;
    modelActivityOdometerLog = null;
    modelActivityServiceLog = null;
    modelActivityContractLog = null;

    isFuelDataLoading = false;
    isOdometerDataLoading = false;
    isServiceDataLoading = false;
    isContractDataLoading = false;

    notifyListeners();
  }

  @override
  void dispose() {
    searchActivityText.dispose();
    super.dispose();
  }

  /// For Test Case
  @protected
  void setFuelTotalCountForTest(int value) {
    _fuelTotalCount = value;
  }

  @protected
  void setOdometerTotalCountForTest(int value) {
    _odometerTotalCount = value;
  }

  @protected
  void setServiceTotalCountForTest(int value) {
    _serviceTotalCount = value;
  }

  @protected
  void setContractTotalCountForTest(int value) {
    _contractTotalCount = value;
  }
}
