import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/services/fleet_capabilities.dart';
import 'package:mobo_projects/core/services/fleet_drivers.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/core/utils/odoo_error_text.dart';
import 'package:mobo_projects/core/utils/remote_search.dart';
import 'package:mobo_projects/core/utils/safe_image_bytes.dart' as safe_image;
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart'
    show FetchedFleetDrivers;
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';
import 'package:mobo_projects/models/model_driver_lists.dart' as drivers;
import 'package:mobo_projects/models/model_driving_history.dart';
import 'package:mobo_projects/models/model_driving_history_vehicles.dart';
import 'package:mobo_projects/models/model_fleet_dashboard_vehicle_data.dart';

/// How the drivers are grouped.
enum DriverGroupBy {
  none('None', 'No grouping — a plain list'),
  city('City', 'Group drivers by city'),
  country('Country', 'Group drivers by country');

  final String label;
  final String subtitle;
  const DriverGroupBy(this.label, this.subtitle);
}

/// Loads the drivers, their vehicles and their driving history.
class DriversPageProvider extends ChangeNotifier {
  TextEditingController driverSearchFilterController = TextEditingController();

  String _searchQuery = "";
  bool get isSearching => _searchQuery.isNotEmpty;

  /// Filters, applied server-side alongside the search query (see
  /// [_buildSearchDomain]).
  final Set<String> selectedFilters = {};
  int get activeFiltersCount => selectedFilters.length;

  static final Map<String, List<dynamic>> _filterDomains = {
    'Has Email': [
      ['email', '!=', false],
      ['email', '!=', ''],
    ],
    'Missing Email': [
      '|',
      ['email', '=', false],
      ['email', '=', ''],
    ],
    'Has Phone': [
      ['phone', '!=', false],
      ['phone', '!=', ''],
    ],
    'Missing Phone': [
      '|',
      ['phone', '=', false],
      ['phone', '=', ''],
    ],
  };

  /// Filter name for drivers that are assigned to a vehicle — the dashboard's
  /// "Active Drivers" figure. `res.partner` has no inverse of
  /// `fleet.vehicle.driver_id`, so the ids are read from the vehicles.
  static const String assignedFilter = 'Assigned to Vehicle';

  Future<List<int>> _assignedDriverIds() async {
    final List vehicles = await OdooSessionManager.callKwWithCompany({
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
        .map((d) => d.first as int)
        .toSet()
        .toList();
  }

  /// Shows exactly the drivers a dashboard figure counted: search text and
  /// every other filter are dropped, then [filter] (if any) is applied.
  Future<void> showOnlyFilter(String? filter) async {
    selectedFilters.clear();
    if (filter != null) selectedFilters.add(filter);
    _searchQuery = '';
    driverSearchFilterController.clear();
    await fetchDrivers(resetPage: true);
  }

  bool isFilterSelected(String filterName) =>
      selectedFilters.contains(filterName);

  void toggleFilter(String filterName) {
    if (selectedFilters.contains(filterName)) {
      selectedFilters.remove(filterName);
    } else {
      selectedFilters.add(filterName);
    }
    notifyListeners();
  }

  Future<void> clearAllFilter() async {
    selectedFilters.clear();

    /// The search text is part of what an empty result's "Clear All" resets.
    _searchQuery = '';
    driverSearchFilterController.clear();

    /// Group By is part of what "Clear All" resets, not just the chips.
    _groupBy = DriverGroupBy.none;
    notifyListeners();
    await fetchDrivers(resetPage: true);
  }

  Future<void> applyFilterAll(BuildContext context) async {
    Navigator.pop(context);
    await fetchDrivers(resetPage: true);
  }

  /// Which field the drivers list is currently grouped by — only meaningful
  /// against the *current page* of [modelDriverLists], same as the server
  /// pagination it's layered on top of.
  DriverGroupBy _groupBy = DriverGroupBy.none;
  DriverGroupBy get groupBy => _groupBy;

  void setGroupBy(DriverGroupBy value) {
    if (_groupBy == value) return;
    _groupBy = value;
    notifyListeners();
  }

  String _groupKeyFor(drivers.Record record) {
    switch (_groupBy) {
      case DriverGroupBy.city:
        final city = record.city?.trim() ?? '';
        return city.isEmpty || city.toLowerCase() == 'false' ? 'None' : city;
      case DriverGroupBy.country:
        final country = record.country?.displayName?.trim() ?? '';
        return country.isEmpty || country.toLowerCase() == 'false'
            ? 'None'
            : country;
      case DriverGroupBy.none:
        return '';
    }
  }

  /// The current page's records split by [groupBy], in first-seen order.
  /// Empty (and therefore unused) when [groupBy] is [DriverGroupBy.none].
  Map<String, List<drivers.Record>> get groupedDrivers {
    if (_groupBy == DriverGroupBy.none) return const {};
    final Map<String, List<drivers.Record>> grouped = {};
    for (final record in modelDriverLists?.records ?? const []) {
      grouped.putIfAbsent(_groupKeyFor(record), () => []).add(record);
    }
    return grouped;
  }

  bool isPageChanging = false;
  bool isLoading = false;
  bool isInitialLoad = true;
  bool isDriverDetailsLoading = false;
  bool isDrivingHistoryLoading = false;

  /// Why the last load of the list, of a driver's page or of a vehicle's
  /// history failed, or null.
  String? loadError;
  String? driverDetailsError;
  String? drivingHistoryError;

  /// Only the newest request of each may fill its screen.
  final RemoteSearch _listRequests = RemoteSearch();
  final RemoteSearch _driverRequests = RemoteSearch();
  final RemoteSearch _historyRequests = RemoteSearch();

  Map<int, bool> vehicleDropdownStatus = {};

  List<ModelDrivingHistoryVehicles> drivingHistory = [];

  drivers.ModelDriverLists? modelDriverLists;

  /// The vehicles and the history of the driver whose page is open.
  ModelFleetDashboardVehicleData? modelFleetDashboardVehicleData;
  ModelDrivingHistory? modelDrivingHistory;

  /// Total count
  int _totalCount = 0;
  int get totalCount => _totalCount;

  /// pagination current page
  int _currentPage = 0;
  int get currentPage => _currentPage;

  /// Pagination length
  static const int _pageSize = 40;
  int get pageSize => _pageSize;

  int get startIndex => (_currentPage * _pageSize) + 1;

  int get endIndex {
    final end = (_currentPage + 1) * _pageSize;
    return end > _totalCount ? _totalCount : end;
  }

  bool get canGoPrevious => _currentPage > 0;
  bool get canGoNext => (_currentPage + 1) * _pageSize < _totalCount;

  Future<void> nextPage() async {
    if (canGoNext) await _goToPage(_currentPage + 1);
  }

  Future<void> previousPage() async {
    if (canGoPrevious) await _goToPage(_currentPage - 1);
  }

  Future<void> _goToPage(int page) async {
    if (isPageChanging || isLoading) return;
    isPageChanging = true;
    notifyListeners();
    final request = _listRequests.begin();
    try {
      final rows = await _readPage(await _buildSearchDomain(), page);
      if (_listRequests.isLatest(request)) _showPage(rows, page);
    } on AccountChangedException {
      // The answer belongs to the account the user has left.
    } catch (e) {
      if (_listRequests.isLatest(request)) {
        loadError = OdooErrorText.message(e);
      }
    } finally {
      isPageChanging = false;
      notifyListeners();
    }
  }

  void _showPage(List<dynamic> rows, int page) {
    _currentPage = page;
    loadError = null;
    modelDriverLists = drivers.ModelDriverLists.fromJson({
      'length': rows.length,
      'records': rows,
    });
  }

  Future<List<dynamic>> _readPage(List<dynamic> domain, int page) async {
    final List<dynamic> rows = await OdooSessionManager.callKwWithCompany({
      'model': 'res.partner',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': domain,
        'limit': _pageSize,
        'offset': page * _pageSize,
        'fields': [
          'id',
          'avatar_128',
          await FetchedFleetDrivers.nameField(),
          'phone',
          'email',
          'city',
          'country_id',
          'commercial_partner_id',
        ],
      },
    });
    await _fillCountryFromCommercialPartner(rows);
    return rows;
  }

  /// A contact that sits under a company (or a driver whose address lives on
  /// its commercial partner) often has no `country_id` of its own, while the
  /// address shown for it in Odoo does carry one. Fill the gap from the
  /// commercial partner so those drivers group under their real country
  /// instead of "None". Best effort: on failure the rows keep
  /// whatever they had.
  Future<void> _fillCountryFromCommercialPartner(List rows) async {
    try {
      final Map<int, int> parentOf = {};
      for (final row in rows) {
        if (row['country_id'] is List) continue;
        final commercial = row['commercial_partner_id'];
        if (commercial is List && commercial.first is int) {
          final int parentId = commercial.first as int;
          if (parentId != row['id']) parentOf[row['id'] as int] = parentId;
        }
      }
      if (parentOf.isEmpty) return;

      final List parents = await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'read',
        'args': [parentOf.values.toSet().toList()],
        'kwargs': {
          'fields': ['country_id'],
        },
      });
      final Map<int, dynamic> countryOf = {
        for (final p in parents) p['id'] as int: p['country_id'],
      };
      for (final row in rows) {
        final parentId = parentOf[row['id']];
        final country = parentId == null ? null : countryOf[parentId];
        if (country is List) row['country_id'] = country;
      }
    } catch (_) {
      // Without the company's country a driver is grouped under "None".
    }
  }

  void resetPagination() {
    _currentPage = 0;
  }

  void toggleVehicleDropdown(int vehicleId) {
    vehicleDropdownStatus[vehicleId] =
        !(vehicleDropdownStatus[vehicleId] ?? false);
    notifyListeners();
  }

  /// Expands or collapses every vehicle's driving-history panel at once.
  void setAllVehicleDropdowns(Iterable<int> vehicleIds, bool expanded) {
    for (final id in vehicleIds) {
      vehicleDropdownStatus[id] = expanded;
    }
    notifyListeners();
  }

  /// Restricts `res.partner` to drivers — see [FleetDrivers]. Reading it means
  /// going through every vehicle, so searching, filtering and paging reuse it.
  List<dynamic>? _driverScope;

  /// Has the next load look up who is a driver again, after a driver was added
  /// or a vehicle changed hands.
  void forgetDriverScope() => _driverScope = null;

  /// build Search Domains
  Future<List<dynamic>> _buildSearchDomain() async {
    final scope = _driverScope ??= await FleetDrivers.domain();
    final List<dynamic> domain = [...scope];
    for (final filter in selectedFilters) {
      final leaves = _filterDomains[filter];
      if (leaves != null) domain.addAll(leaves);
    }
    if (selectedFilters.contains(assignedFilter)) {
      domain.add(['id', 'in', await _assignedDriverIds()]);
    }
    if (_searchQuery.isNotEmpty) {
      domain.addAll([
        '|',
        '|',
        [await FetchedFleetDrivers.nameField(), 'ilike', _searchQuery],
        ['phone', 'ilike', _searchQuery],
        ['email', 'ilike', _searchQuery],
      ]);
    }
    return domain;
  }

  /// Decode Image
  Uint8List? decodeBase64Image(String? base64Str) {
    if (base64Str == null || base64Str.isEmpty) return null;
    try {
      final bytes = base64Decode(base64Str);
      if (bytes.length < 200) return null;
      return bytes;
    } catch (e) {
      return null;
    }
  }

  /// Loads the vehicles a driver has now, and every vehicle they had before.
  ///
  /// [silent] keeps the current content on screen (no loading skeleton) — used
  /// by pull-to-refresh, whose own spinner already shows progress.
  Future<void> fetchDriverDetails(int driverId, {bool silent = false}) async {
    final request = _driverRequests.begin();
    if (!silent) {
      /// Never the previous driver's vehicles under this driver's name.
      modelFleetDashboardVehicleData = null;
      modelDrivingHistory = null;
      vehicleDropdownStatus.clear();
      isDriverDetailsLoading = true;
    }
    driverDetailsError = null;
    notifyListeners();

    try {
      final byDriver = [
        ['driver_id', '=', driverId],
      ];
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final List<dynamic> vehicles = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'fleet.vehicle',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': byDriver,
            'fields': ['license_plate', 'model_id', 'driver_id'],
          },
        },
      );
      final List<dynamic> history = await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.assignation.log',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': byDriver,
          'fields': [
            'id',
            'vehicle_id',
            'driver_id',
            if (hasHrFleet) 'driver_employee_id',
            'date_start',
            'date_end',
            if (hasHrFleet) 'attachment_number',
          ],
          'order': 'date_start desc',
        },
      });
      if (!_driverRequests.isLatest(request)) return;
      modelFleetDashboardVehicleData = ModelFleetDashboardVehicleData.fromJson(
        List<Map<String, dynamic>>.from(vehicles),
      );
      modelDrivingHistory = ModelDrivingHistory.fromJson({
        'length': history.length,
        'records': history,
      });
    } on AccountChangedException {
      // The answer belongs to the account the user has left.
    } catch (e) {
      if (_driverRequests.isLatest(request)) {
        driverDetailsError = OdooErrorText.message(e);
      }
    } finally {
      if (_driverRequests.isLatest(request)) {
        isDriverDetailsLoading = false;
        notifyListeners();
      }
    }
  }

  ImageProvider? safeMemoryImage(Uint8List? bytes) =>
      safe_image.safeMemoryImage(bytes);

  /// Fetch Drivers
  ///
  /// [resetPage] goes to the first page of a new search or filter. Without it
  /// this is a refresh, which also looks up again who is a driver.
  Future<void> fetchDrivers({bool resetPage = false}) async {
    final request = _listRequests.begin();
    if (!resetPage) forgetDriverScope();
    isLoading = true;
    notifyListeners();
    try {
      final domain = await _buildSearchDomain();
      final int count = await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'search_count',
        'args': [domain],
        'kwargs': {},
      });

      /// The list may have become shorter than the page on screen.
      final lastPage = count == 0 ? 0 : (count - 1) ~/ _pageSize;
      final page = resetPage || _currentPage > lastPage ? 0 : _currentPage;
      final rows = await _readPage(domain, page);
      if (!_listRequests.isLatest(request)) return;
      _totalCount = count;
      _showPage(rows, page);
    } on AccountChangedException {
      // The answer belongs to the account the user has left.
    } catch (e) {
      if (_listRequests.isLatest(request)) {
        loadError = OdooErrorText.message(e);
      }
    } finally {
      if (_listRequests.isLatest(request)) {
        isLoading = false;
        isInitialLoad = false;
        notifyListeners();
      }
    }
  }

  /// Update Driver search
  ///
  /// `MoboSearchField` already debounces keystrokes before calling this, so
  /// it fires the fetch immediately rather than debouncing a second time.
  void updateDriverSearch(String query) {
    _searchQuery = query.trim();
    fetchDrivers(resetPage: true);
  }

  /// Loads who drove [vehicleId], and when.
  Future<void> fetchVehicleDrivingHistory({required int vehicleId}) async {
    final request = _historyRequests.begin();
    drivingHistory = [];
    drivingHistoryError = null;
    isDrivingHistoryLoading = true;
    notifyListeners();
    try {
      final history = await FetchFleetManager.fetchDrivingHistory(
        vehicleId: vehicleId,
      );
      if (_historyRequests.isLatest(request)) drivingHistory = history;
    } on AccountChangedException {
      // The answer belongs to the account the user has left.
    } catch (e) {
      if (_historyRequests.isLatest(request)) {
        drivingHistoryError = OdooErrorText.message(e);
      }
    } finally {
      if (_historyRequests.isLatest(request)) {
        isDrivingHistoryLoading = false;
        notifyListeners();
      }
    }
  }

  void clearOnLogout() {
    /// Answers still on their way belong to the previous account.
    _listRequests.begin();
    _driverRequests.begin();
    _historyRequests.begin();
    loadError = null;
    driverDetailsError = null;
    drivingHistoryError = null;

    ///  Reset pagination
    _totalCount = 0;
    _currentPage = 0;
    isPageChanging = false;

    ///  Reset search
    _searchQuery = "";
    _driverScope = null;
    driverSearchFilterController.clear();

    ///  Reset filters / group-by
    selectedFilters.clear();
    _groupBy = DriverGroupBy.none;

    ///  Clear models / cached data
    modelDriverLists = null;
    modelFleetDashboardVehicleData = null;
    modelDrivingHistory = null;
    drivingHistory = [];

    ///  Reset UI state
    isLoading = false;
    isInitialLoad = true;
    vehicleDropdownStatus.clear();
    isDriverDetailsLoading = false;
    isDrivingHistoryLoading = false;

    notifyListeners();
  }

  /// for test case
  @visibleForTesting
  void setTotalCountForTest(int count) {
    _totalCount = count;
  }
}
