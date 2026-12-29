import 'package:flutter/material.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/utils/odoo_error_text.dart';
import 'package:mobo_projects/features/activity/amount_input.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart'
    show FetchedFleetDrivers;
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';
import 'package:mobo_projects/core/utils/page_cursor.dart';
import 'package:mobo_projects/core/utils/remote_search.dart';
import 'package:mobo_projects/core/designs/widget_snackbar.dart';
import 'package:mobo_projects/models/model_service_type_list.dart';
import 'package:mobo_projects/core/services/odoo_field_support.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/models/model_vendors_list.dart';
import 'package:mobo_projects/models/model_add_log_drivers_list.dart';
import 'package:mobo_projects/core/services/fleet_capabilities.dart';
import 'package:mobo_projects/core/services/fleet_fuel_types.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';

/// State of the service and fuel form: its fields, pickers and saving.
class AddServiceFuelLogProvider extends ChangeNotifier with PagedLoading {
  /// Why the last action failed, ready to show. Null when nothing needs to be
  /// said, such as after the user switched account while it was running.
  String? saveErrorMessage;

  String _driverSearch = "";
  String _vehicleSearch = "";
  String _serviceTypeSearch = "";
  String _vendorSearch = "";
  final RemoteSearch _vehicleRemote = RemoteSearch();
  final RemoteSearch _serviceRemote = RemoteSearch();
  final RemoteSearch _vendorRemote = RemoteSearch();
  final RemoteSearch _driverRemote = RemoteSearch();

  bool isVehicleLoading = false;
  bool isServiceLoading = false;
  bool isVendorLoading = false;

  bool showVehicleList = false;
  bool showServiceList = false;
  bool showVendorsList = false;
  bool showDriversList = false;

  bool vehicleError = false;
  bool serviceError = false;

  /// Set when the corresponding picker's list fails to load from Odoo —
  /// distinct from [vehicleError]/[serviceError], which mean "required
  /// field left empty" on submit.
  bool vehicleListError = false;
  bool serviceListError = false;

  /// Paging for the four dropdowns: each fetch returns one page of 20, and a
  /// scroll to the end of the list asks for the next (see [PageCursor]).
  final PageCursor _vehiclePage = PageCursor();
  final PageCursor _servicePage = PageCursor();
  final PageCursor _vendorPage = PageCursor();
  final PageCursor _driverPage = PageCursor();

  bool get isVehicleLoadingMore => _vehiclePage.loadingMore;
  bool get isServiceLoadingMore => _servicePage.loadingMore;
  bool get isVendorLoadingMore => _vendorPage.loadingMore;
  bool get isDriverLoadingMore => _driverPage.loadingMore;
  bool vendorListError = false;
  bool driverListError = false;

  bool isSaveLoading = false;
  bool isDriverLoading = false;

  /// Non-null while editing an existing `fleet.vehicle.log.services` record
  /// (fuel and service logs are the same model, split by `service_type_id`).
  /// Cleared by [resetFieldForm], since this provider is a single app-wide
  /// instance shared by every open of this page (see main.dart).
  int? logId;
  bool get isEditMode => logId != null;
  bool isLoadingDetails = false;
  bool loadDetailsError = false;

  /// Raw `state` value of the record being edited (e.g. `running`), driving
  /// the statusbar in [AddServiceFuelLogPage] — mirrors Odoo's own statusbar
  /// widget on the service log form.
  String? serviceState;

  /// `[value, label]` pairs from the model's own `state` selection field —
  /// fetched once via `fields_get` so the bar's segments/labels always match
  /// whatever this Odoo instance actually defines, instead of guessing them.
  List<List<dynamic>> stateOptions = [];
  bool isStateOptionsLoading = false;
  bool isStateUpdating = false;

  /// Raw ids from the record being edited, kept separately from
  /// [selectedVehicle]/[selectedServiceType]/etc. so the update payload
  /// still has a value for a field the user never touched (the matching
  /// picker list may not even be loaded yet) while still letting a picker
  /// selection override it.
  int? _prefilledVehicleId;
  int? _prefilledServiceTypeId;
  int? _prefilledVendorId;
  int? _prefilledDriverId;

  /// The values the open log had when it was loaded, so that an update sends
  /// only what the user changed. Odoo adds an odometer reading every time it
  /// is sent one, even the same one.
  Map<String, dynamic> _loadedValues = {};
  double _loadedOdometer = 0;

  /// The text that goes with the current vehicle, service type, driver and
  /// vendor. Text that differs from it was typed without picking anything
  /// from the list.
  String _vehicleText = '';
  String _serviceTypeText = '';
  String _driverText = '';
  String _vendorText = '';

  /// Changes whenever the form starts over, so an answer still on its way for
  /// the previous log is dropped.
  int _formToken = 0;

  VehicleItem? selectedVehicle;
  ModelVehicleList? modelVehicleList;

  VendorItem? selectedVendor;
  ModelVendorsList? modelVendorsList;

  ServiceTypeItem? selectedServiceType;
  ModelServiceTypeList? modelServiceTypeList;

  /// The driver as an employee, which Odoo keeps next to the driver when its
  /// employees module is installed.
  int? purchaserEmployeeId;

  DriverItem? selectedDriver;
  ModelAddLogDriversList? modelDriversList;

  final TextEditingController driverController = TextEditingController();
  final TextEditingController descriptionController = TextEditingController();
  final TextEditingController vehicleController = TextEditingController();
  final TextEditingController serviceTypeController = TextEditingController();
  final TextEditingController vendorController = TextEditingController();
  final TextEditingController dateController = TextEditingController();
  final TextEditingController odometerController = TextEditingController();
  final TextEditingController notesController = TextEditingController();
  final TextEditingController costController = TextEditingController();

  bool get canSave =>
      (selectedVehicle != null || _prefilledVehicleId != null) &&
      (selectedServiceType != null || _prefilledServiceTypeId != null);

  /// Whether there's a usable vehicle to save — either freshly picked from
  /// the dropdown, or still the untouched value loaded from the record.
  bool get hasVehicleSelection =>
      selectedVehicle != null || _prefilledVehicleId != null;

  /// See [hasVehicleSelection].
  bool get hasServiceTypeSelection =>
      selectedServiceType != null || _prefilledServiceTypeId != null;

  /// The chosen service type, picked or loaded from the record.
  int? get serviceTypeId => selectedServiceType?.id ?? _prefilledServiceTypeId;

  List<VehicleItem> get filteredVehicles =>
      modelVehicleList?.records ?? const [];

  List<ServiceTypeItem> get filteredServiceTypes =>
      modelServiceTypeList?.records ?? const [];

  List<VendorItem> get filteredVendors => modelVendorsList?.records ?? const [];

  List<DriverItem> get filteredDrivers => modelDriversList?.records ?? const [];

  /// Opens or closes the vehicle list.
  Future<void> toggleVehicleList(BuildContext context) async {
    final opening = !showVehicleList;

    /// Closing the list leaves a real choice in the field, or nothing.
    if (!opening) {
      validateTypedVehicle(context);
    }

    showVehicleList = opening;
    _vehicleRemote.cancelPending();
    _vehicleSearch = "";
    notifyListeners();

    if (opening) await fetchVehiclesList();
  }

  Future<void> toggleServiceList(BuildContext context) async {
    final opening = !showServiceList;

    /// Closing the list leaves a real choice in the field, or nothing.
    if (!opening) {
      validateTypedService(context);
    }

    showServiceList = opening;
    _serviceRemote.cancelPending();
    _serviceTypeSearch = "";
    notifyListeners();

    if (opening) await fetchServiceList();
  }

  Future<void> toggleVendorsList() async {
    final opening = !showVendorsList;
    showVendorsList = !showVendorsList;
    _vendorRemote.cancelPending();
    _vendorSearch = "";
    notifyListeners();

    if (opening) await fetchVendorsList();
  }

  Future<void> toggleDriversList() async {
    final opening = !showDriversList;
    showDriversList = !showDriversList;
    _driverRemote.cancelPending();
    _driverSearch = "";
    notifyListeners();

    if (opening) await fetchDriversList();
  }

  /// Searches the vehicles as the user types.
  void updateVehicleSearch(String value) {
    _vehicleSearch = value;

    /// Emptying the text means nothing is chosen any more — drop the
    /// selection so the list stops marking it and it isn't submitted.
    if (value.trim().isEmpty &&
        (selectedVehicle != null || _prefilledVehicleId != null)) {
      selectedVehicle = null;
      _prefilledVehicleId = null;
      _vehicleText = '';
      notifyListeners();
    }
    _vehicleRemote.schedule(() => fetchVehiclesList(query: _vehicleSearch));
  }

  void updateServiceTypeSearch(String value) {
    _serviceTypeSearch = value;
    if (value.trim().isEmpty &&
        (selectedServiceType != null || _prefilledServiceTypeId != null)) {
      selectedServiceType = null;
      _prefilledServiceTypeId = null;
      _serviceTypeText = '';
      notifyListeners();
    }
    _serviceRemote.schedule(() => fetchServiceList(query: _serviceTypeSearch));
  }

  void updateVendorsSearch(String value) {
    _vendorSearch = value;
    if (value.trim().isEmpty &&
        (selectedVendor != null || _prefilledVendorId != null)) {
      selectedVendor = null;
      _prefilledVendorId = null;
      _vendorText = '';
      notifyListeners();
    }
    _vendorRemote.schedule(() => fetchVendorsList(query: _vendorSearch));
  }

  void updateDriverSearch(String value) {
    _driverSearch = value;
    if (value.trim().isEmpty &&
        (selectedDriver != null || _prefilledDriverId != null)) {
      _clearDriver();
      notifyListeners();
    }
    _driverRemote.schedule(() => fetchDriversList(query: _driverSearch));
  }

  void _clearDriver() {
    selectedDriver = null;
    _prefilledDriverId = null;
    purchaserEmployeeId = null;
    _driverText = '';
    if (driverController.text.isNotEmpty) driverController.clear();
  }

  /// Pre-selects [vehicleId] on a new log opened from a vehicle's own screen.
  Future<void> prefillVehicle(int vehicleId) async {
    final token = _formToken;
    try {
      final result = await FetchFleetManager.fetchVehicles(
        vehicleId: vehicleId,
        limit: 1,
      );
      if (token != _formToken || hasVehicleSelection) return;
      if (result.records.isNotEmpty) selectVehicle(result.records.first);
    } catch (_) {
      // The field stays empty and the user picks the vehicle.
    }
  }

  static String _vehicleLabel(VehicleItem vehicle) =>
      "${vehicle.model.name} / ${vehicle.licensePlate}";

  /// Takes [vehicle] for the log, together with its current driver.
  void selectVehicle(VehicleItem vehicle) {
    selectedVehicle = vehicle;
    _vehicleText = _vehicleLabel(vehicle);
    vehicleController.text = _vehicleText;
    _vehicleSearch = "";
    showVehicleList = false;
    vehicleError = false;
    autoSelectDriverFromVehicle(vehicle);
    notifyListeners();
  }

  void selectVendor(VendorItem vendor) {
    selectedVendor = vendor;
    _vendorText = vendor.name;
    vendorController.text = vendor.name;
    _vendorSearch = "";
    showVendorsList = false;
    notifyListeners();
  }

  void selectServiceType(ServiceTypeItem serviceType) {
    selectedServiceType = serviceType;
    _serviceTypeText = serviceType.name;
    serviceTypeController.text = serviceType.name;
    _serviceTypeSearch = "";
    showServiceList = false;
    serviceError = false;
    notifyListeners();
  }

  bool isCreatingServiceType = false;

  /// `fleet.service.type.category` is a *required* selection in Odoo
  /// (`contract` / `service`), so a create that omits it is rejected outright
  /// — which is what made every "Create new service type" here fail. There is
  /// no `fuel` category (see `FleetFuelTypes`), so both the service and the
  /// fuel side of this form create a `service` type; the picker's own fetch
  /// doesn't filter by category, so the new type stays visible either way.
  static const String serviceCategory = 'service';

  /// Creates a new `fleet.service.type` and immediately selects it. When Odoo
  /// refuses it, [saveErrorMessage] says why.
  Future<bool> createAndSelectServiceType(String name) async {
    if (isCreatingServiceType) return false;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;

    final token = _formToken;
    saveErrorMessage = null;
    isCreatingServiceType = true;
    notifyListeners();
    try {
      final dynamic created = await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.service.type',
        'method': 'create',
        'args': [
          {'name': trimmed, 'category': serviceCategory},
        ],
        'kwargs': {},
      });
      final int newId = created is List ? created.first as int : created as int;

      final newType = ServiceTypeItem(
        id: newId,
        name: trimmed,
        category: serviceCategory,
      );

      final records = [...?modelServiceTypeList?.records, newType];
      modelServiceTypeList = ModelServiceTypeList(
        length: records.length,
        records: records,
      );
      if (token == _formToken) selectServiceType(newType);
      return true;
    } on AccountChangedException {
      return false;
    } catch (e) {
      saveErrorMessage = OdooErrorText.message(e);
      return false;
    } finally {
      isCreatingServiceType = false;
      notifyListeners();
    }
  }

  /// Takes [driver] for the log. The employee linked to the previous driver
  /// goes with it, unless this is still the same person.
  void selectDriver(DriverItem driver) {
    if (selectedVehicle?.driver.id == driver.id) {
      purchaserEmployeeId = selectedVehicle?.driverEmployee.id;
    } else if (_loadedValues['purchaser_id'] == driver.id) {
      final employee = _loadedValues['purchaser_employee_id'];
      purchaserEmployeeId = employee is int ? employee : null;
    } else {
      purchaserEmployeeId = null;
    }
    selectedDriver = driver;
    _driverText = driver.name;
    driverController.text = driver.name;
    _driverSearch = "";
    showDriversList = false;
    notifyListeners();
  }

  /// Required Fields validation
  bool validateRequiredFields() {
    vehicleError = selectedVehicle == null && _prefilledVehicleId == null;
    serviceError =
        selectedServiceType == null && _prefilledServiceTypeId == null;
    notifyListeners();
    return !(vehicleError || serviceError);
  }

  /// One page of vehicles for [term], starting at [offset].
  Future<List<dynamic>> _vehiclesPage(String term, int offset) async {
    final bool hasHrFleet = await FleetCapabilities.hasHrFleet();

    /// Dropped to what this server defines rather than assumed, so one
    /// field a given Odoo series or module set lacks can't empty the whole
    /// picker (Odoo fails the entire read on the first unknown name).
    final List<String> fields =
        await OdooFieldSupport.filterFields('fleet.vehicle', [
          'id',
          'active',
          'license_plate',
          'model_id',
          'category_id',
          'manager_id',
          'driver_id',
          if (hasHrFleet) 'driver_employee_id',
          'future_driver_id',
          if (hasHrFleet) 'future_driver_employee_id',
          'log_drivers',
          'vin_sn',
          'co2',
          'acquisition_date',
          'tag_ids',
          'state_id',
          'contract_renewal_due_soon',
          'contract_renewal_overdue',
          'contract_state',
          'company_id',
        ]);

    return await OdooSessionManager.callKwWithCompany({
      'model': 'fleet.vehicle',
      'method': 'search_read',
      'args': [
        if (term.isNotEmpty)
          [
            '|',
            ['license_plate', 'ilike', term],
            ['model_id', 'ilike', term],
          ],
      ],
      'kwargs': {
        'limit': _vehiclePage.pageSize,
        'offset': offset,
        'fields': fields,
      },
    });
  }

  /// First page of vehicles matching [query], for the vehicle list.
  Future<void> fetchVehiclesList({String query = ''}) async {
    final token = _vehicleRemote.begin();
    final term = query.trim();

    try {
      isVehicleLoading = true;
      _vehiclePage.loadingMore = false;
      vehicleListError = false;
      notifyListeners();

      final response = await _vehiclesPage(term, 0);
      if (!_vehicleRemote.isLatest(token)) return;
      modelVehicleList = ModelVehicleList.fromJson(response);
      _vehiclePage.startedWith(term, response.length);
    } catch (_) {
      if (!_vehicleRemote.isLatest(token)) return;
      vehicleListError = true;
    } finally {
      if (_vehicleRemote.isLatest(token)) {
        isVehicleLoading = false;
        notifyListeners();
      }
    }
  }

  /// First page of service types matching [query].
  Future<void> fetchServiceList({String query = ''}) async {
    final token = _serviceRemote.begin();
    final term = query.trim();
    try {
      isServiceLoading = true;
      _servicePage.loadingMore = false;
      serviceListError = false;
      notifyListeners();
      final List<dynamic> response = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'fleet.service.type',
          'method': 'search_read',
          'args': [
            if (term.isNotEmpty)
              [
                ['name', 'ilike', term],
              ],
          ],
          'kwargs': {
            'limit': _servicePage.pageSize,
            'fields': ['id', 'name', 'category'],
          },
        },
      );
      if (!_serviceRemote.isLatest(token)) return;
      modelServiceTypeList = ModelServiceTypeList.fromJson(response);
      _servicePage.startedWith(term, response.length);
    } catch (e) {
      if (!_serviceRemote.isLatest(token)) return;
      serviceListError = true;
    } finally {
      if (_serviceRemote.isLatest(token)) {
        isServiceLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreServiceTypes() => loadMorePage<dynamic>(
    page: _servicePage,
    remote: _serviceRemote,
    searching: isServiceLoading,
    fetchPage: (term, offset) async {
      final List<dynamic> response = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'fleet.service.type',
          'method': 'search_read',
          'args': [
            if (term.isNotEmpty)
              [
                ['name', 'ilike', term],
              ],
          ],
          'kwargs': {
            'limit': _servicePage.pageSize,
            'offset': offset,
            'fields': ['id', 'name', 'category'],
          },
        },
      );
      return response;
    },
    append: (response) {
      /// A type created from this form was appended locally, so it can also
      /// turn up in a later page — skip anything already in the list.
      final loaded = modelServiceTypeList?.records ?? const <ServiceTypeItem>[];
      final known = loaded.map((t) => t.id).toSet();
      final next = ModelServiceTypeList.fromJson(
        response,
      ).records.where((t) => !known.contains(t.id));
      final records = [...loaded, ...next];
      modelServiceTypeList = ModelServiceTypeList(
        length: records.length,
        records: records,
      );
    },
  );

  Future<void> loadMoreVehicles() => loadMorePage<dynamic>(
    page: _vehiclePage,
    remote: _vehicleRemote,
    searching: isVehicleLoading,
    fetchPage: _vehiclesPage,
    append: (response) {
      final loaded = modelVehicleList?.records ?? const <VehicleItem>[];
      final known = loaded.map((v) => v.id).toSet();
      final next = ModelVehicleList.fromJson(
        response,
      ).records.where((v) => !known.contains(v.id));
      final records = [...loaded, ...next];
      modelVehicleList = ModelVehicleList(
        length: records.length,
        records: records,
      );
    },
  );

  Future<void> loadMoreVendors() => loadMorePage<dynamic>(
    page: _vendorPage,
    remote: _vendorRemote,
    searching: isVendorLoading,
    fetchPage: _vendorsPage,
    append: (response) {
      final loaded = modelVendorsList?.records ?? const <VendorItem>[];
      final known = loaded.map((v) => v.id).toSet();
      final next = ModelVendorsList.fromJson(
        response,
      ).records.where((v) => !known.contains(v.id));
      final records = [...loaded, ...next];
      modelVendorsList = ModelVendorsList(
        length: records.length,
        records: records,
      );
    },
  );

  Future<void> loadMoreDrivers() => loadMorePage<dynamic>(
    page: _driverPage,
    remote: _driverRemote,
    searching: isDriverLoading,
    fetchPage: _driversPage,
    append: (response) {
      final loaded = modelDriversList?.records ?? const <DriverItem>[];
      final known = loaded.map((d) => d.id).toSet();
      final next = ModelAddLogDriversList.fromJson(
        response,
      ).records.where((d) => !known.contains(d.id));
      final records = [...loaded, ...next];
      modelDriversList = ModelAddLogDriversList(
        length: records.length,
        records: records,
      );
    },
  );

  /// One page of vendors for [term], starting at [offset].
  Future<List<dynamic>> _vendorsPage(String term, int offset) async {
    final nameField = await FetchedFleetDrivers.nameField();
    return await OdooSessionManager.callKwWithCompany({
      'model': 'res.partner',
      'method': 'search_read',
      'args': [
        if (term.isNotEmpty)
          [
            '|',
            [nameField, 'ilike', term],
            ['phone', 'ilike', term],
          ],
      ],
      'kwargs': {
        'limit': _vendorPage.pageSize,
        'offset': offset,
        'fields': [
          'id',
          'avatar_128',
          'write_date',
          nameField,
          'vat',
          'email',
          'phone',
          'user_id',
        ],
      },
    });
  }

  /// First page of vendors matching [query].
  Future<void> fetchVendorsList({String query = ''}) async {
    final token = _vendorRemote.begin();
    final term = query.trim();
    try {
      isVendorLoading = true;
      _vendorPage.loadingMore = false;
      vendorListError = false;
      notifyListeners();
      final response = await _vendorsPage(term, 0);
      if (!_vendorRemote.isLatest(token)) return;
      modelVendorsList = ModelVendorsList.fromJson(response);
      _vendorPage.startedWith(term, response.length);
    } catch (e) {
      if (!_vendorRemote.isLatest(token)) return;
      vendorListError = true;
    } finally {
      if (_vendorRemote.isLatest(token)) {
        isVendorLoading = false;
        notifyListeners();
      }
    }
  }

  /// One page of drivers for [term], starting at [offset].
  Future<List<dynamic>> _driversPage(String term, int offset) async {
    return await OdooSessionManager.callKwWithCompany({
      'model': 'res.partner',
      'method': 'search_read',
      'args': [
        if (term.isNotEmpty)
          [
            '|',
            ['name', 'ilike', term],
            ['phone', 'ilike', term],
          ],
      ],
      'kwargs': {
        'limit': _driverPage.pageSize,
        'offset': offset,
        'fields': ['id', 'name', 'phone', 'email', 'avatar_128'],
      },
    });
  }

  /// First page of drivers matching [query].
  Future<void> fetchDriversList({String query = ''}) async {
    final token = _driverRemote.begin();
    final term = query.trim();
    try {
      isDriverLoading = true;
      _driverPage.loadingMore = false;
      driverListError = false;
      notifyListeners();
      final response = await _driversPage(term, 0);
      if (!_driverRemote.isLatest(token)) return;
      modelDriversList = ModelAddLogDriversList.fromJson(response);
      _driverPage.startedWith(term, response.length);
    } catch (e) {
      if (!_driverRemote.isLatest(token)) return;
      driverListError = true;
    } finally {
      if (_driverRemote.isLatest(token)) {
        isDriverLoading = false;
        notifyListeners();
      }
    }
  }

  /// Sets the log date from the date field, as the `yyyy-MM-dd` text Odoo
  /// expects. `null` (a cleared field) empties it.
  void setSelectedDate(DateTime? date) {
    if (date == null) {
      dateController.clear();
    } else {
      dateController.text = _formatDate(date);
    }
    notifyListeners();
  }

  static String _formatDate(DateTime date) =>
      "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";

  /// Loads an existing fuel/service log into the form so it can be edited.
  /// Many2one fields come back from `read` as `[id, display_name]` (or
  /// `false` when unset) — kept as raw ids/text here rather than requiring
  /// the picker lists to already be loaded and matched by id.
  Future<void> fetchServiceLogDetails(int id) async {
    final token = ++_formToken;
    isLoadingDetails = true;
    loadDetailsError = false;
    notifyListeners();
    try {
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final dateField = await OdooSessionManager.fleetServiceDateField();
      final List<dynamic> response = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'fleet.vehicle.log.services',
          'method': 'read',
          'args': [
            [id],
          ],
          'kwargs': {
            'fields': [
              dateField,
              'description',
              'service_type_id',
              'vehicle_id',
              'odometer',
              'purchaser_id',
              if (hasHrFleet) 'purchaser_employee_id',
              'vendor_id',
              'notes',
              'amount',
              'state',
            ],
          },
        },
      );
      if (token != _formToken) return;

      if (response.isEmpty) {
        loadDetailsError = true;
        return;
      }

      _fillForm(response.first as Map<String, dynamic>, dateField);
      _loadedValues = _formValues(dateField: dateField, hasHrFleet: hasHrFleet);
      logId = id;
    } on AccountChangedException {
      // The answer belongs to the previous account.
    } catch (_) {
      if (token == _formToken) loadDetailsError = true;
    } finally {
      if (token == _formToken) {
        isLoadingDetails = false;
        notifyListeners();
      }
    }
  }

  void _fillForm(Map<String, dynamic> record, String dateField) {
    String text(String field) =>
        record[field] is String ? record[field] as String : '';
    (int, String)? link(String field) {
      final value = record[field];
      return value is List && value.length > 1
          ? (value[0] as int, value[1].toString())
          : null;
    }

    serviceState = record['state'] is String ? record['state'] : null;
    dateController.text = text(dateField);
    descriptionController.text = text('description');
    notesController.text = text('notes');
    costController.text = record['amount']?.toString() ?? '';
    odometerController.text = record['odometer']?.toString() ?? '';
    _loadedOdometer = AmountInput.parse(odometerController.text) ?? 0;

    final vehicle = link('vehicle_id');
    _prefilledVehicleId = vehicle?.$1;
    _vehicleText = vehicle?.$2 ?? '';
    vehicleController.text = _vehicleText;

    final serviceType = link('service_type_id');
    _prefilledServiceTypeId = serviceType?.$1;
    _serviceTypeText = serviceType?.$2 ?? '';
    serviceTypeController.text = _serviceTypeText;

    final vendor = link('vendor_id');
    _prefilledVendorId = vendor?.$1;
    _vendorText = vendor?.$2 ?? '';
    vendorController.text = _vendorText;

    final purchaser = link('purchaser_id');
    _prefilledDriverId = purchaser?.$1;
    _driverText = purchaser?.$2 ?? '';
    driverController.text = _driverText;
    purchaserEmployeeId = link('purchaser_employee_id')?.$1;
  }

  /// The form as Odoo field values, without the odometer reading, which has
  /// rules of its own (see [_newOdometerReading]). Call [_formProblem] first:
  /// an amount that can't be read is not reported here.
  Map<String, dynamic> _formValues({
    required String dateField,
    required bool hasHrFleet,
  }) {
    dynamic orFalse(String text) => text.trim().isEmpty ? false : text;

    return {
      dateField: orFalse(dateController.text),
      'description': orFalse(descriptionController.text),
      'service_type_id': serviceTypeId ?? false,
      'vehicle_id': selectedVehicle?.id ?? _prefilledVehicleId ?? false,
      'purchaser_id': selectedDriver?.id ?? _prefilledDriverId ?? false,
      if (hasHrFleet) 'purchaser_employee_id': purchaserEmployeeId ?? false,
      'vendor_id': selectedVendor?.id ?? _prefilledVendorId ?? false,
      'notes': orFalse(notesController.text),
      'amount': AmountInput.parse(costController.text) ?? 0.0,
    };
  }

  /// What the user has to correct before the form can be saved, or null.
  String? _formProblem() {
    bool notPicked(TextEditingController controller, String chosen) =>
        controller.text.trim().isNotEmpty &&
        controller.text.trim() != chosen.trim();

    if (notPicked(driverController, _driverText)) {
      return 'Driver: please choose it from the list, or clear the field.';
    }
    if (notPicked(vendorController, _vendorText)) {
      return 'Vendor: please choose it from the list, or clear the field.';
    }

    final unreadable =
        AmountInput.problem('Odometer Value', odometerController.text) ??
        AmountInput.problem('Cost', costController.text);
    if (unreadable != null) return unreadable;

    final odometer = AmountInput.parse(odometerController.text) ?? 0;
    if (odometer < 0) return "Odometer Value: it can't be below 0.";
    if (odometer == 0 && _loadedOdometer > 0) {
      return "Odometer Value: Odoo doesn't allow a reading to be removed. "
          'Please type the correct value.';
    }
    return null;
  }

  /// The reading to send to Odoo, or null when there is none or it is still
  /// the one that was loaded: Odoo logs a new reading for every value it is
  /// sent, and refuses an empty one.
  double? _newOdometerReading() {
    final value = AmountInput.parse(odometerController.text) ?? 0;
    return value > 0 && value != _loadedOdometer ? value : null;
  }

  /// Loads the `state` field's own selection list (value/label pairs) once,
  /// so the statusbar always reflects whatever stages this Odoo instance
  /// actually defines instead of a hardcoded guess.
  Future<void> fetchServiceStateOptions() async {
    if (stateOptions.isNotEmpty || isStateOptionsLoading) return;
    try {
      isStateOptionsLoading = true;
      notifyListeners();

      final response = await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.log.services',
        'method': 'fields_get',
        'args': [
          ['state'],
        ],
        'kwargs': {
          'attributes': ['selection'],
        },
      });

      final raw = response['state']?['selection'];
      if (raw is List) {
        stateOptions = raw.map((e) => List<dynamic>.from(e as List)).toList();
      }
    } catch (e) {
      // Bar just stays hidden if this fails — not worth a snackbar for a
      // background metadata fetch.
    } finally {
      isStateOptionsLoading = false;
      notifyListeners();
    }
  }

  /// Moves the service/fuel log being edited to a different `state` — the
  /// mobile equivalent of clicking a stage on Odoo's own statusbar widget.
  /// When Odoo refuses it, [saveErrorMessage] says why.
  Future<bool> updateServiceState(String newState) async {
    if (logId == null || isStateUpdating || newState == serviceState) {
      return false;
    }

    final token = _formToken;
    saveErrorMessage = null;
    isStateUpdating = true;
    notifyListeners();
    try {
      await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.log.services',
        'method': 'write',
        'args': [
          [logId],
          {'state': newState},
        ],
        'kwargs': {},
      });

      if (token == _formToken) serviceState = newState;
      return true;
    } on AccountChangedException {
      return false;
    } catch (e) {
      saveErrorMessage = OdooErrorText.message(e);
      return false;
    } finally {
      isStateUpdating = false;
      notifyListeners();
    }
  }

  /// Whether the chosen service type counts as fuel, which decides the tab the
  /// log is listed in. False when that can't be found out.
  Future<bool> isFuelLog() async {
    try {
      return (await FleetFuelTypes.ids()).contains(serviceTypeId);
    } catch (_) {
      return false;
    }
  }

  /// Saves what the user changed on the open log. Returns false when the form
  /// needs a correction or Odoo refused it; [saveErrorMessage] says why, and
  /// the form keeps what was typed.
  Future<bool> updateServiceLog() async {
    if (isSaveLoading || logId == null) return false;
    if (!validateRequiredFields()) return false;
    saveErrorMessage = _formProblem();
    if (saveErrorMessage != null) {
      notifyListeners();
      return false;
    }

    isSaveLoading = true;
    notifyListeners();
    try {
      final values = _formValues(
        dateField: await OdooSessionManager.fleetServiceDateField(),
        hasHrFleet: _loadedValues.containsKey('purchaser_employee_id'),
      );
      final changes = Map.of(values)
        ..removeWhere((field, value) => value == _loadedValues[field]);

      /// Odoo fills the driver in again from the vehicle when either changes,
      /// unless it is told who drove.
      const driverFields = ['purchaser_id', 'purchaser_employee_id'];
      if (changes.containsKey('vehicle_id') ||
          driverFields.any(changes.containsKey)) {
        for (final field in driverFields) {
          if (values.containsKey(field)) changes[field] = values[field];
        }
      }

      final odometer = _newOdometerReading();
      if (odometer != null) changes['odometer'] = odometer;

      if (changes.isNotEmpty) {
        await OdooSessionManager.callKwWithCompany({
          'model': 'fleet.vehicle.log.services',
          'method': 'write',
          'args': [
            [logId],
            changes,
          ],
          'kwargs': {},
        });
      }
      resetFieldForm();
      return true;
    } on AccountChangedException {
      return false;
    } catch (e) {
      saveErrorMessage = OdooErrorText.message(e);
      return false;
    } finally {
      isSaveLoading = false;
      notifyListeners();
    }
  }

  /// Creates the log. Returns false when the form needs a correction or Odoo
  /// refused it; [saveErrorMessage] says why, and the form keeps what was
  /// typed.
  Future<bool> createServiceLog() async {
    if (isSaveLoading) return false;
    if (!validateRequiredFields()) return false;
    saveErrorMessage = _formProblem();
    if (saveErrorMessage != null) {
      notifyListeners();
      return false;
    }

    isSaveLoading = true;
    notifyListeners();
    try {
      final dateField = await OdooSessionManager.fleetServiceDateField();
      final values = _formValues(
        dateField: dateField,
        hasHrFleet: await FleetCapabilities.hasHrFleet(),
      );
      if (values[dateField] == false) {
        values[dateField] = _formatDate(DateTime.now());
      }
      values['state'] = 'new';

      final odometer = _newOdometerReading();
      if (odometer != null) values['odometer'] = odometer;

      await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.log.services',
        'method': 'create',
        'args': [values],
        'kwargs': {},
      });
      resetFieldForm();
      return true;
    } on AccountChangedException {
      return false;
    } catch (e) {
      saveErrorMessage = OdooErrorText.message(e);
      return false;
    } finally {
      isSaveLoading = false;
      notifyListeners();
    }
  }

  /// Takes over the driver of [vehicle], or nobody when it has none.
  void autoSelectDriverFromVehicle(VehicleItem vehicle) {
    _clearDriver();
    purchaserEmployeeId = vehicle.driverEmployee.id;
    final driverId = vehicle.driver.id;
    if (driverId == null) return;

    /// The driver list is a server-side search result (first 20 matches), so
    /// the vehicle's driver may not be in it — fall back to the vehicle's own
    /// driver reference.
    selectedDriver =
        modelDriversList?.records
            .where((driver) => driver.id == driverId)
            .firstOrNull ??
        DriverItem(
          id: driverId,
          name: vehicle.driver.name,
          phone: "-",
          email: "-",
        );
    _driverText = selectedDriver!.name;
    driverController.text = _driverText;
    _driverSearch = "";
    showDriversList = false;
  }

  /// Checks that the text in the vehicle field is the chosen vehicle. Text
  /// typed in full counts as a choice when exactly one listed vehicle has it;
  /// anything else is cleared with a message.
  void validateTypedVehicle(BuildContext context) {
    final typed = vehicleController.text.trim();
    if (typed.isEmpty) return;
    if (hasVehicleSelection && typed == _vehicleText.trim()) {
      vehicleError = false;
      return;
    }

    final matches = filteredVehicles
        .where((v) => _vehicleLabel(v).toLowerCase() == typed.toLowerCase())
        .toList();
    if (matches.length == 1) {
      selectVehicle(matches.single);
      return;
    }

    _prefilledVehicleId = null;
    selectedVehicle = null;
    _vehicleText = '';
    vehicleController.clear();
    vehicleError = true;
    notifyListeners();
    _showNotPresent(context, "Selected vehicle is not present");
  }

  /// Checks that the text in the service type field is the chosen type, like
  /// [validateTypedVehicle].
  void validateTypedService(BuildContext context) {
    final typed = serviceTypeController.text.trim();
    if (typed.isEmpty) return;
    if (hasServiceTypeSelection && typed == _serviceTypeText.trim()) {
      serviceError = false;
      return;
    }

    final matches = filteredServiceTypes
        .where((s) => s.name.trim().toLowerCase() == typed.toLowerCase())
        .toList();
    if (matches.length == 1) {
      selectServiceType(matches.single);
      return;
    }

    _prefilledServiceTypeId = null;
    selectedServiceType = null;
    _serviceTypeText = '';
    serviceTypeController.clear();
    serviceError = true;
    notifyListeners();
    _showNotPresent(context, "Selected service type is not present");
  }

  void _showNotPresent(BuildContext context, String message) {
    final navigator = Navigator.maybeOf(context, rootNavigator: true);

    /// Without a navigator the red text under the field still says it.
    if (navigator == null) return;
    CustomSnackbar.showError(navigator.context, message);
  }

  /// Empties the form for the next log.
  void resetFieldForm() {
    _formToken++;
    isLoadingDetails = false;
    _loadedValues = {};
    _loadedOdometer = 0;
    descriptionController.clear();
    vehicleController.clear();
    driverController.clear();
    serviceTypeController.clear();
    dateController.clear();
    odometerController.clear();
    costController.clear();
    vendorController.clear();
    notesController.clear();
    selectedVehicle = null;
    selectedDriver = null;
    selectedVendor = null;
    selectedServiceType = null;
    purchaserEmployeeId = null;
    vehicleError = false;
    serviceError = false;
    showVehicleList = false;
    showServiceList = false;
    showVendorsList = false;
    showDriversList = false;
    logId = null;
    loadDetailsError = false;
    serviceState = null;
    _prefilledVehicleId = null;
    _prefilledServiceTypeId = null;
    _prefilledVendorId = null;
    _prefilledDriverId = null;
    _vehicleText = '';
    _serviceTypeText = '';
    _driverText = '';
    _vendorText = '';
    notifyListeners();
  }

  @override
  void dispose() {
    _vehicleRemote.dispose();
    _serviceRemote.dispose();
    _vendorRemote.dispose();
    _driverRemote.dispose();
    descriptionController.dispose();
    vehicleController.dispose();
    driverController.dispose();
    serviceTypeController.dispose();
    vendorController.dispose();
    dateController.dispose();
    odometerController.dispose();
    notesController.dispose();
    costController.dispose();
    super.dispose();
  }

  /// Forgets everything of the account being left.
  void clearOnLogout() {
    resetFieldForm();
    stateOptions = [];
    modelVehicleList = null;
    modelVendorsList = null;
    modelServiceTypeList = null;
    _vehiclePage.reset();
    _servicePage.reset();
    _vendorPage.reset();
    _driverPage.reset();
    modelDriversList = null;

    /// Lists still on their way belong to the account being left.
    for (final remote in [
      _vehicleRemote,
      _serviceRemote,
      _vendorRemote,
      _driverRemote,
    ]) {
      remote
        ..cancelPending()
        ..begin();
    }
    isVehicleLoading = false;
    isServiceLoading = false;
    isVendorLoading = false;
    isDriverLoading = false;
    vehicleListError = false;
    serviceListError = false;
    vendorListError = false;
    driverListError = false;
    isSaveLoading = false;
    _vehicleSearch = "";
    _serviceTypeSearch = "";
    _vendorSearch = "";
    _driverSearch = "";
    notifyListeners();
  }
}
