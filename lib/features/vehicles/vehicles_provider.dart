import 'package:flutter/material.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/core/utils/odoo_error_text.dart';
import 'package:mobo_projects/core/utils/remote_search.dart';
import 'package:mobo_projects/models/model_fleet_dashboard_vehicle_data.dart';

/// How the vehicles are grouped.
enum VehicleGroupBy {
  none('None', 'No grouping — a plain list'),
  category('Vehicle Type', 'Group by Car, Bike, etc.'),
  state('Status', 'Group by current vehicle status');

  final String label;
  final String subtitle;
  const VehicleGroupBy(this.label, this.subtitle);
}

/// Loads, searches and groups the vehicles of the [VehiclesPage].
class VehiclesProvider extends ChangeNotifier {
  bool isLoading = true;
  bool isClearingAllFields = false;
  bool isFilterApplying = false;
  bool hasLoadedOnce = false;

  /// Why the last load failed, or null. The rows then no longer match the
  /// filters, so the page shows this instead of them.
  String? loadError;

  final RemoteSearch _requests = RemoteSearch();
  bool _isFetching = false;

  final Set<String> selectedFilters = {};

  String _searchText = '';

  List<dynamic> _currentDomain = [];
  List<FleetVehicle> filteredVehicles = [];

  /// Which field the vehicles list is currently grouped by — "None" keeps
  /// the plain flat list; the others split [filteredVehicles] into
  /// collapsible sections (see [groupedVehicles]).
  VehicleGroupBy _groupBy = VehicleGroupBy.none;
  VehicleGroupBy get groupBy => _groupBy;

  void setGroupBy(VehicleGroupBy value) {
    if (_groupBy == value) return;
    _groupBy = value;
    notifyListeners();
  }

  String _groupKeyFor(FleetVehicle vehicle) {
    switch (_groupBy) {
      case VehicleGroupBy.category:
        final type = vehicle.vehicleType.trim();
        if (type.isEmpty || type.toLowerCase() == 'false') {
          return 'Uncategorized';
        }
        return type[0].toUpperCase() + type.substring(1);
      case VehicleGroupBy.state:
        final state = vehicle.state.trim();
        return state.isEmpty || state == '-' || state.toLowerCase() == 'false'
            ? 'None'
            : state;
      case VehicleGroupBy.none:
        return '';
    }
  }

  /// [filteredVehicles] split by [groupBy], in first-seen order. Empty (and
  /// therefore unused) when [groupBy] is [VehicleGroupBy.none].
  Map<String, List<FleetVehicle>> get groupedVehicles {
    if (_groupBy == VehicleGroupBy.none) return const {};
    final Map<String, List<FleetVehicle>> grouped = {};
    for (final vehicle in filteredVehicles) {
      grouped.putIfAbsent(_groupKeyFor(vehicle), () => []).add(vehicle);
    }
    return grouped;
  }

  TextEditingController searchFilterController = TextEditingController();

  void _setDomain(List<dynamic> domain) {
    _currentDomain = domain;
  }

  int get activeFiltersCount => selectedFilters.length;

  /// PAGINATION
  int _totalCount = 0;
  int get totalCount => _totalCount;

  static const int _pageSize = 40;
  int get pageSize => _pageSize;

  int _currentPage = 0;
  int get currentPage => _currentPage;
  int get startIndex => (_currentPage * _pageSize) + 1;

  int get endIndex {
    final end = (_currentPage + 1) * _pageSize;
    return end > _totalCount ? _totalCount : end;
  }

  bool get canGoPrevious => _currentPage > 0;
  bool get canGoNext => (_currentPage + 1) * _pageSize < _totalCount;

  Future<void> applyFilterAll(BuildContext context) async {
    Navigator.pop(context);
    await applyVehicleTypeFilter();
  }

  /// Filter Toggle Setting
  bool isFilterSelected(String filterName) {
    return selectedFilters.contains(filterName);
  }

  void toggleFilter(String filterName) {
    if (selectedFilters.contains(filterName)) {
      selectedFilters.remove(filterName);
    } else {
      selectedFilters.add(filterName);
    }
    notifyListeners();
  }

  void clearSelectedFilters() {
    selectedFilters.clear();
    notifyListeners();
  }

  /// Apply Vehicle Type Filter (Car/Bike)
  Future<void> applyVehicleTypeFilter() async {
    isFilterApplying = true;
    notifyListeners();
    await _loadFirstPage();
    isFilterApplying = false;
    notifyListeners();
  }

  /// Loads the first page of what the search text and the filters leave.
  Future<void> _loadFirstPage() async =>
      fetchVehicles(domain: await _domain(), resetPage: true, fetchCount: true);

  /// The search text and the selected filters as an Odoo domain.
  Future<List<dynamic>> _domain() async {
    /// Odoo 20 replaced `plan_to_change_car`/`plan_to_change_bike` with the
    /// single `plan_to_change_vehicle`; filtering on the old names there fails
    /// with "Invalid field". These mirror each version's own search-view
    /// domains for "Available" and "Planned for Change".
    final bool isOdoo20 =
        await OdooSessionManager.getServerMajorVersion() >= 20;

    final List<dynamic> plannedDomain = isOdoo20
        ? [
            ["plan_to_change_vehicle", "=", true],
          ]
        : [
            "|",
            "&",
            ["vehicle_type", "=", "bike"],
            ["plan_to_change_bike", "=", true],
            "&",
            ["vehicle_type", "=", "car"],
            ["plan_to_change_car", "=", true],
          ];

    final List<dynamic> availableDomain = isOdoo20
        ? [
            "&",
            ["future_driver_id", "=", false],
            "|",
            ["driver_id", "=", false],
            ["plan_to_change_vehicle", "=", true],
          ]
        : [
            "&",
            ["future_driver_id", "=", false],
            "|",
            ["driver_id", "=", false],
            "|",
            "&",
            ["plan_to_change_car", "=", true],
            ["vehicle_type", "=", "car"],
            "&",
            ["plan_to_change_bike", "=", true],
            ["vehicle_type", "=", "bike"],
          ];

    /// Same grouping as Odoo's own search view: filters in one group are OR'd
    /// together, and the groups are AND'd with each other.
    final Map<String, List<dynamic>> availabilityGroup = {
      "Available": availableDomain,
      "Planned for Change": plannedDomain,
    };
    final Map<String, List<dynamic>> typeGroup = {
      "Car": [
        ['vehicle_type', '=', 'car'],
      ],
      "Bike": [
        ['vehicle_type', '=', 'bike'],
      ],
      "Trailer Hook": [
        ["trailer_hook", "=", true],
      ],
    };
    final Map<String, List<dynamic>> needActionGroup = {
      "Need Action": [
        "|",
        ["contract_renewal_due_soon", "=", true],
        ["contract_renewal_overdue", "=", true],
      ],
    };

    /// Matches the dashboard's "Vehicle (in use)" figure: a vehicle with a
    /// driver assigned (archived ones are excluded by Odoo's default).
    final Map<String, List<dynamic>> usageGroup = {
      "In Use": [
        ["driver_id", "!=", false],
      ],
    };
    final Map<String, List<dynamic>> archivedGroup = {
      "Archived": [
        ["active", "=", false],
      ],
    };

    List<dynamic> orGroup(Map<String, List<dynamic>> group) {
      final parts = [
        for (final e in group.entries)
          if (selectedFilters.contains(e.key)) e.value,
      ];
      if (parts.isEmpty) return const [];
      return [
        for (var i = 0; i < parts.length - 1; i++) '|',
        for (final part in parts) ...part,
      ];
    }

    final List<dynamic> search = _searchText.isEmpty
        ? const []
        : [
            '|',
            '|',
            '|',
            '|',
            ['license_plate', 'ilike', _searchText],
            ['model_id', 'ilike', _searchText],
            ['driver_id', 'ilike', _searchText],
            ['category_id', 'ilike', _searchText],
            ['tag_ids', 'ilike', _searchText],
          ];

    final groups = [
      search,
      orGroup(availabilityGroup),
      orGroup(typeGroup),
      orGroup(needActionGroup),
      orGroup(usageGroup),
      orGroup(archivedGroup),
    ].where((g) => g.isNotEmpty).toList();

    return [
      for (var i = 0; i < groups.length - 1; i++) '&',
      for (final g in groups) ...g,
    ];
  }

  Future<void> nextPage() async {
    if (canGoNext) await _goToPage(_currentPage + 1);
  }

  Future<void> previousPage() async {
    if (canGoPrevious) await _goToPage(_currentPage - 1);
  }

  Future<void> _goToPage(int page) async {
    /// The count and the filters on their way may leave fewer pages.
    if (_isFetching) return;
    final previous = _currentPage;
    _currentPage = page;
    await fetchVehicles(domain: _currentDomain);
    if (loadError != null && _currentPage == page) _currentPage = previous;
  }

  Future<void> fetchVehicles({
    List<dynamic> domain = const [],
    bool resetPage = false,
    bool fetchCount = false,
  }) async {
    if (resetPage) _currentPage = 0;
    _setDomain(domain);
    final request = _requests.begin();
    _isFetching = true;
    try {
      final odooClient = OdooSessionManager.callKwWithCompany;
      var page = _currentPage;

      int? count;
      if (fetchCount) {
        final int total = await odooClient({
          'model': 'fleet.vehicle',
          'method': 'search_count',
          'args': [domain],
          'kwargs': {},
        });
        count = total;

        /// The list may have become shorter than the page on screen.
        final lastPage = total == 0 ? 0 : (total - 1) ~/ _pageSize;
        if (page > lastPage) page = lastPage;
      }

      ///  fetch page data
      final List<dynamic> vehicleList = await odooClient({
        'model': 'fleet.vehicle',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': domain,
          'limit': _pageSize,
          'offset': page * _pageSize,
          'fields': [
            'image_128',
            'license_plate',
            'model_id',
            'category_id',

            /// Needed by the Status group-by: without it every vehicle's
            /// state parses as "-" and they all land in one unnamed group.
            'state_id',
            'driver_id',
            'future_driver_id',
            'tag_ids',
            'vehicle_type',
            'active',
          ],
        },
      });

      if (!_requests.isLatest(request)) return;

      filteredVehicles = vehicleList
          .map((e) => FleetVehicle.fromJson(e))
          .toList();
      if (count != null) _totalCount = count;
      _currentPage = page;
      loadError = null;
      hasLoadedOnce = true;
    } on AccountChangedException {
      // The answer belongs to the account the user has left.
    } catch (e) {
      if (_requests.isLatest(request)) loadError = OdooErrorText.message(e);
    } finally {
      if (_requests.isLatest(request)) {
        _isFetching = false;
        isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Loads the list again from its first page, keeping search and filters.
  Future<void> refreshVehicles() async {
    isLoading = true;
    notifyListeners();
    await _loadFirstPage();
  }

  /// Loads the page on screen again after a vehicle was added or changed.
  Future<void> reloadPage() async =>
      fetchVehicles(domain: await _domain(), fetchCount: true);

  /// Loads the list the first time the page opens.
  Future<void> fetchVehiclesPageData() async {
    if (hasLoadedOnce) return;
    isLoading = true;
    notifyListeners();

    await _loadFirstPage();
  }

  /// Shows the vehicles matching [query] among those the filters leave.
  Future<void> searchFilteredVehicles(String query) async {
    _searchText = query.trim();
    await _loadFirstPage();
  }

  /// Shows exactly the vehicles a dashboard figure counted: search text and
  /// every other filter are dropped, then [filter] (if any) is applied.
  Future<void> showOnlyFilter(String? filter) async {
    isClearingAllFields = true;
    searchFilterController.clear();
    _searchText = '';
    selectedFilters.clear();
    if (filter != null) selectedFilters.add(filter);
    await applyVehicleTypeFilter();
    isClearingAllFields = false;
    notifyListeners();
  }

  Future<void> clearAllFilter() async {
    isClearingAllFields = true;
    searchFilterController.clear();
    _searchText = '';

    selectedFilters.clear();

    /// Group By is part of what the filter sheet's "Clear All" promises to
    /// reset — without this the list stayed grouped (and the Group By tab
    /// kept its old selection) after everything else was cleared.
    _groupBy = VehicleGroupBy.none;
    notifyListeners();
    await _loadFirstPage();

    isClearingAllFields = false;
    notifyListeners();
  }

  void clearOnLogout() {
    /// Answers still on their way belong to the previous account.
    _requests.begin();
    _isFetching = false;
    loadError = null;
    filteredVehicles = [];
    _totalCount = 0;
    _currentPage = 0;
    _currentDomain = [];
    hasLoadedOnce = false;

    ///  Filters & selections
    selectedFilters.clear();

    /// Provider instances outlive a logout / account switch, so a previous
    /// session's Group By would otherwise be applied to the next account.
    _groupBy = VehicleGroupBy.none;

    ///  UI flags
    isLoading = false;
    isFilterApplying = false;
    isClearingAllFields = false;

    searchFilterController.clear();
    _searchText = '';

    notifyListeners();
  }

  /// for Test case
  @visibleForTesting
  void setTotalCountForTest(int count) {
    _totalCount = count;
  }
}
