import 'dart:convert';
import 'dart:developer';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:mobo_projects/models/model_fleet_dashboard_vehicle_data.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/model_driver_model_list.dart' as drivers;
import '../../models/model_vehicle_model_list.dart' as vehicles;

enum VehicleGroupBy {
  none('None', 'No grouping — a plain list'),
  category('Vehicle Type', 'Group by Car, Bike, etc.'),
  state('Status', 'Group by current vehicle status');

  final String label;
  final String subtitle;
  const VehicleGroupBy(this.label, this.subtitle);
}

class VehiclesProvider extends ChangeNotifier {
  bool isLoading = true;
  bool isVehiclesPageDataLoading = false;
  bool isClearingAllFields = false;
  bool isFilterApplying = false;
  bool hasLoadedOnce = false;

  bool _showVehicleDropDown = false;
  bool get showVehicleDropDown => _showVehicleDropDown;

  bool _showDriverDropDown = false;
  bool get showDriverDropDown => _showDriverDropDown;

  bool _showVehicleTextFormField = false;
  bool get showVehicleTextFormField => _showVehicleTextFormField;

  String? _selectedFilterContainerToggle;
  String? get selectedFilterContainerToggle => _selectedFilterContainerToggle;

  String? selectedDriverName;
  String userName = "";

  Uint8List? userImageBytes;

  ModelFleetDashboardVehicleData? modelFleetDashboardVehicleData;
  vehicles.ModelVehicleModelList? modelVehicleModelList;
  drivers.ModelDriverModelList? modelDriverModelList;

  /// Set when the one-shot startup fetch of vehicle-model/driver reference
  /// data fails, so a caller can surface it instead of the list silently
  /// staying empty. Neither has a UI consumer wired up yet — see the
  /// caller's note.
  bool vehicleModelListError = false;
  bool driverModelListError = false;

  final Set<String> selectedFilters = {};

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
        final category = vehicle.category.trim();
        return category.isEmpty || category.toLowerCase() == 'false'
            ? 'Uncategorized'
            : category;
      case VehicleGroupBy.state:
        final state = vehicle.state.trim();
        return state.isEmpty || state.toLowerCase() == 'false'
            ? 'Unknown'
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
  TextEditingController searchFilterBrandTextController =
      TextEditingController();
  TextEditingController searchFilterDriverTextController =
      TextEditingController();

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

  /// Functions vehicles count
  Future<void> fetchVehicleCount({List<dynamic> domain = const []}) async {
    final odooClient = await OdooSessionManager.callKwWithCompany;

    final response = await odooClient({
      'model': 'fleet.vehicle',
      'method': 'search_count',
      'args': [domain],
      'kwargs': {},
    });

    _totalCount = response as int;
    notifyListeners();
  }

  void showVehicleModelDropdownFunction(bool value) {
    _showVehicleDropDown = value;
    notifyListeners();
  }

  void showDriverModelDropdownFunction(bool value) {
    _showDriverDropDown = value;
    notifyListeners();
  }

  void selectDriver(String? driverName) {
    selectedDriverName = driverName ?? "";
    searchFilterDriverTextController.text = selectedDriverName.toString();
    showDriverModelDropdownFunction(false);
    notifyListeners();
  }

  Future<void> fetchVehiclesWithLoading({
    List<dynamic> domain = const [],
  }) async {
    try {
      isLoading = true;
      notifyListeners();
      await fetchVehicles(domain: domain);
    } catch (e) {
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void showVehicleTextFormFieldFunction(bool value) {
    _showVehicleTextFormField = value;
    notifyListeners();
  }

  /// Provider Calling
  VehiclesProvider() {
    searchFilterBrandTextController.addListener(onFilterVehicleModel);
    fetchUserDetails();
    filterVehicleModel();
    filterDriverModel();
  }

  String? selectedBrandName;

  void selectBrand(String? brandName) {
    selectedBrandName = brandName ?? "";
    searchFilterBrandTextController.text = selectedBrandName.toString();
    showVehicleModelDropdownFunction(false);
    notifyListeners();
  }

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

    final groups = [
      orGroup(availabilityGroup),
      orGroup(typeGroup),
      orGroup(needActionGroup),
      orGroup(usageGroup),
      orGroup(archivedGroup),
    ].where((g) => g.isNotEmpty).toList();

    final List<dynamic> domain = [
      for (var i = 0; i < groups.length - 1; i++) '&',
      for (final g in groups) ...g,
    ];

    await fetchVehicles(domain: domain, resetPage: true, fetchCount: true);
    isFilterApplying = false;
    notifyListeners();
  }

  void onFilterVehicleModel() {
    if (isClearingAllFields) return;
    final brandName = searchFilterBrandTextController.text.trim();
    filterByBrandName(brandName);
  }

  Future<void> nextPage() async {
    if (!canGoNext) return;
    _currentPage++;
    await fetchVehicles(domain: _currentDomain);
  }

  Future<void> previousPage() async {
    if (!canGoPrevious) return;
    _currentPage--;
    await fetchVehicles(domain: _currentDomain);
  }

  /// User Details
  Future<void> fetchUserDetails() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? dbName = prefs.getString('database');
      final String? serverUrl = prefs.getString('serverUrl');
      final String? email = prefs.getString('email');
      final String? password = prefs.getString('password');
      int? id = prefs.getInt('sessionUserId');

      if ([dbName, serverUrl, email, password].contains(null)) return;

      final odooClient = await OdooSessionManager.callKwWithCompany;

      if (id != null) {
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
              userImageBytes = base64Decode(imageBase64);
            } catch (e) {
              userImageBytes = null;
            }
          }
          notifyListeners();
        }
      }
    } catch (e) {}
  }

  Future<void> fetchVehicles({
    List<dynamic> domain = const [],
    bool resetPage = false,
    bool fetchCount = false,
  }) async {
    try {
      if (resetPage) _currentPage = 0;
      _setDomain(domain);

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final offset = _currentPage * _pageSize;

      if (fetchCount) {
        final count = await odooClient({
          'model': 'fleet.vehicle',
          'method': 'search_count',
          'args': [domain],
          'kwargs': {},
        });

        _totalCount = count as int;
      }

      ///  fetch page data
      final List<dynamic> vehicleList = await odooClient({
        'model': 'fleet.vehicle',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': domain,
          'limit': _pageSize,
          'offset': offset,
          'fields': [
            'image_128',
            'license_plate',
            'model_id',
            'category_id',
            'driver_id',
            'future_driver_id',
            'tag_ids',
            'vehicle_type',
            'active',
          ],
        },
      });

      filteredVehicles = vehicleList
          .map((e) => FleetVehicle.fromJson(e))
          .toList();

      notifyListeners();
    } catch (e) {}
  }

  Future<void> refreshVehicles() async {
    isLoading = true;
    notifyListeners();
    await fetchVehicles(domain: [], resetPage: true, fetchCount: true);
    isLoading = false;
    notifyListeners();
  }

  /// Fetch Vehicle Details
  Future<void> fetchVehiclesPageData() async {
    if (hasLoadedOnce) return;
    isLoading = true;
    notifyListeners();

    await fetchVehicles(
      domain: [],
      resetPage: false,
      fetchCount: _totalCount == 0,
    );

    isLoading = false;
    hasLoadedOnce = true;
    notifyListeners();
  }

  /// Fetch Vehicle Model data
  Future<void> filterVehicleModel() async {
    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;

      final List<dynamic> vehicleModelList = await odooClient({
        'model': 'fleet.vehicle.model',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': [
            'id',
            'brand_id',
            'name',
            'vehicle_count',
            'vehicle_type',
            'default_co2',
          ],
        },
      });

      final records = vehicleModelList.map((e) {
        Map<String, dynamic> recordJson = Map<String, dynamic>.from(e);
        if (recordJson["brand_id"] != null && recordJson["brand_id"] is List) {
          recordJson["brand"] = {
            "id": recordJson["brand_id"][0],
            "name": recordJson["brand_id"][1],
          };
        }
        return vehicles.Record.fromJson(recordJson);
      }).toList();
      modelVehicleModelList = vehicles.ModelVehicleModelList(
        length: records.length,
        records: records,
      );
      vehicleModelListError = false;

      notifyListeners();
    } catch (e) {
      vehicleModelListError = true;
      notifyListeners();
    }
  }

  /// Fetch Driver Model data
  Future<void> filterDriverModel() async {
    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;

      final List<dynamic> driverModelList = await odooClient({
        'model': 'res.partner',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': ['id', 'complete_name'],
        },
      });
      final records = driverModelList.map((e) {
        Map<String, dynamic> recordJson = Map<String, dynamic>.from(e);

        return drivers.Record.fromJson(recordJson);
      }).toList();
      modelDriverModelList = drivers.ModelDriverModelList(
        length: records.length,
        records: records,
      );
      driverModelListError = false;
      notifyListeners();
    } catch (e) {
      driverModelListError = true;
      notifyListeners();
    }
  }

  void showKeyboardAfterBuild(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusScope.of(context).requestFocus(FocusNode());
    });
  }

  /// Search filter VehicleData
  Future<void> searchFilteredVehicles(String query) async {
    await fetchVehicles(
      resetPage: true,
      fetchCount: true,
      domain: [
        '|',
        '|',
        '|',
        '|',
        ['license_plate', 'ilike', query],
        ['model_id', 'ilike', query],
        ['driver_id', 'ilike', query],
        ['category_id', 'ilike', query],
        ['tag_ids', 'ilike', query],
      ],
    );
  }

  /// Clear Search Field
  Future<void> clearList() async {
    searchFilterController.clear();
    await fetchVehicles(domain: [], resetPage: true, fetchCount: true);
    notifyListeners();
  }

  /// Shows exactly the vehicles a dashboard figure counted: search text and
  /// every other filter are dropped, then [filter] (if any) is applied.
  Future<void> showOnlyFilter(String? filter) async {
    isClearingAllFields = true;
    searchFilterController.clear();
    searchFilterBrandTextController.clear();
    searchFilterDriverTextController.clear();
    selectedBrandName = null;
    selectedDriverName = null;
    selectedFilters.clear();
    if (filter != null) selectedFilters.add(filter);
    await applyVehicleTypeFilter();
    isClearingAllFields = false;
  }

  Future<void> clearAllFilter() async {
    isClearingAllFields = true;
    searchFilterController.clear();
    searchFilterBrandTextController.clear();
    searchFilterDriverTextController.clear();

    selectedBrandName = null;
    selectedDriverName = null;
    selectedFilters.clear();
    _currentPage = 0;
    _currentDomain = [];
    notifyListeners();
    await fetchVehicles(domain: [], resetPage: true, fetchCount: true);

    isClearingAllFields = false;
  }

  Future<void> filterByBrandName(String brandName) async {
    if (brandName.isEmpty) {
      notifyListeners();
      return;
    }

    await fetchVehicles(
      domain: [
        ['model_id', 'ilike', brandName],
      ],
    );
  }

  void setSelectedFilterContainerToggle(String value) {
    if (_selectedFilterContainerToggle == value) {
      _selectedFilterContainerToggle = "";
    } else {
      _selectedFilterContainerToggle = value;
    }
    notifyListeners();
  }

  void clearOnLogout() {
    ///  User info
    userName = "-";
    userImageBytes = null;

    ///  Vehicle & dashboard data
    modelFleetDashboardVehicleData = null;
    filteredVehicles.clear();
    _totalCount = 0;
    _currentPage = 0;
    _currentDomain = [];
    hasLoadedOnce = false;

    ///  Filters & selections
    selectedFilters.clear();
    selectedBrandName = null;
    selectedDriverName = null;
    _selectedFilterContainerToggle = null;

    ///  UI flags
    isVehiclesPageDataLoading = false;
    isLoading = false;
    isFilterApplying = false;
    _showVehicleDropDown = false;
    _showDriverDropDown = false;
    _showVehicleTextFormField = false;

    ///  Clear controllers safely
    isClearingAllFields = true;

    searchFilterController.clear();
    searchFilterBrandTextController.clear();
    searchFilterDriverTextController.clear();

    isClearingAllFields = false;

    notifyListeners();
  }

  /// for Test case
  @visibleForTesting
  void setTotalCountForTest(int count) {
    _totalCount = count;
  }
}
