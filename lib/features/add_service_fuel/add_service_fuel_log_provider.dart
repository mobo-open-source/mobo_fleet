import 'dart:developer';
import 'package:flutter/material.dart';
import 'package:mobo_projects/core/designs/widget_snackbar.dart';
import 'package:mobo_projects/core/widgets/mobo_date_picker.dart';
import 'package:mobo_projects/models/model_service_type_list.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/models/model_vendors_list.dart';
import 'package:mobo_projects/models/model_add_log_drivers_list.dart';
import 'package:mobo_projects/core/services/fleet_capabilities.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';

class AddServiceFuelLogProvider extends ChangeNotifier {
  String _driverSearch = "";
  String _vehicleSearch = "";
  String _serviceTypeSearch = "";
  String _vendorSearch = "";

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
  int? _prefilledPurchaserEmployeeId;

  /// The exact text each field was prefilled with in [fetchServiceLogDetails]
  /// — i.e. Odoo's own `display_name` for the record, which doesn't
  /// necessarily match the picker's own `"<model> / <plate>"`-style display
  /// format. [validateTypedVehicle]/[validateTypedService] compare against
  /// these (rather than re-matching the picker list) to tell "untouched
  /// prefilled value" apart from "user typed something that isn't a real
  /// option", so a valid prefilled record is never wrongly rejected.
  String? _prefilledVehicleText;
  String? _prefilledServiceTypeText;

  VehicleItem? selectedVehicle;
  ModelVehicleList? modelVehicleList;

  VendorItem? selectedVendor;
  ModelVendorsList? modelVendorsList;

  ServiceTypeItem? selectedServiceType;
  ModelServiceTypeList? modelServiceTypeList;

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

  DateTime initialDate = DateTime.now();

  bool get canSave =>
      (selectedVehicle != null || _prefilledVehicleId != null) &&
      (selectedServiceType != null || _prefilledServiceTypeId != null);

  /// Whether there's a usable vehicle to save — either freshly picked from
  /// the dropdown, or still the untouched value loaded from the record
  /// (`validateTypedVehicle`'s "trust guard" doesn't repopulate
  /// [selectedVehicle], so callers must check this instead of that field
  /// directly after validating).
  bool get hasVehicleSelection =>
      selectedVehicle != null || _prefilledVehicleId != null;

  /// See [hasVehicleSelection].
  bool get hasServiceTypeSelection =>
      selectedServiceType != null || _prefilledServiceTypeId != null;

  ///Filters search
  List<VehicleItem> get filteredVehicles {
    if (modelVehicleList == null) return [];

    if (_vehicleSearch.isEmpty) {
      return modelVehicleList!.records;
    }

    final query = _vehicleSearch.toLowerCase();

    return modelVehicleList!.records.where((v) {
      return v.model.name.toLowerCase().contains(query) ||
          v.licensePlate.toLowerCase().contains(query) ||
          v.driver.name.toLowerCase().contains(query);
    }).toList();
  }

  List<ServiceTypeItem> get filteredServiceTypes {
    if (modelServiceTypeList == null) return [];
    if (_serviceTypeSearch.isEmpty) {
      return modelServiceTypeList!.records;
    }
    final query = _serviceTypeSearch.toLowerCase();
    return modelServiceTypeList!.records.where((v) {
      return v.name.toLowerCase().contains(query);
    }).toList();
  }

  List<VendorItem> get filteredVendors {
    if (modelVendorsList == null) return [];
    if (_vendorSearch.isEmpty) {
      return modelVendorsList!.records;
    }
    final query = _vendorSearch.toLowerCase();
    return modelVendorsList!.records.where((v) {
      return v.name.toLowerCase().contains(query);
    }).toList();
  }

  List<DriverItem> get filteredDrivers {
    if (modelDriversList == null) return [];

    if (_driverSearch.isEmpty) {
      return modelDriversList!.records;
    }

    final query = _driverSearch.toLowerCase();
    return modelDriversList!.records.where((d) {
      return d.name.toLowerCase().contains(query) ||
          d.phone.toLowerCase().contains(query);
    }).toList();
  }

  ///Toggle List
  Future<void> toggleVehicleList(BuildContext context) async {
    final opening = !showVehicleList;

    ///  validate when closing dropdown
    if (!opening) {
      validateTypedVehicle(context);
    }

    showVehicleList = !showVehicleList;
    notifyListeners();

    if (opening &&
        (modelVehicleList == null || modelVehicleList!.records.isEmpty)) {
      await fetchVehiclesList();
    }
  }

  Future<void> toggleServiceList(BuildContext context) async {
    final opening = !showServiceList;

    ///  validate when closing dropdown
    if (!opening) {
      validateTypedService(context);
    }

    showServiceList = !showServiceList;
    notifyListeners();

    if (opening &&
        (modelServiceTypeList == null ||
            modelServiceTypeList!.records.isEmpty)) {
      await fetchServiceList();
    }
  }

  Future<void> toggleVendorsList() async {
    final opening = !showVendorsList;
    showVendorsList = !showVendorsList;
    notifyListeners();

    if (opening &&
        (modelVendorsList == null || modelVendorsList!.records.isEmpty)) {
      await fetchVendorsList();
    }
  }

  Future<void> toggleDriversList() async {
    final opening = !showDriversList;
    showDriversList = !showDriversList;
    notifyListeners();

    if (opening &&
        (modelDriversList == null || modelDriversList!.records.isEmpty)) {
      await fetchDriversList();
    }
  }

  /// Update Search
  void updateVehicleSearch(String value) {
    _vehicleSearch = value;
    notifyListeners();
  }

  void updateServiceTypeSearch(String value) {
    _serviceTypeSearch = value;
    notifyListeners();
  }

  void updateVendorsSearch(String value) {
    _vendorSearch = value;
    notifyListeners();
  }

  void updateDriverSearch(String value) {
    _driverSearch = value;
    notifyListeners();
  }

  ///Select Vehicle from dropdown
  void selectVehicle(VehicleItem vehicle) {
    selectedVehicle = vehicle;
    vehicleController.text = "${vehicle.model.name} / ${vehicle.licensePlate}";
    purchaserEmployeeId = vehicle.driverEmployee.id;
    _vehicleSearch = "";
    showVehicleList = false;
    vehicleError = false;
    autoSelectDriverFromVehicle(vehicle);
    notifyListeners();
  }

  /// Select Vendor
  void selectVendor(VendorItem vendor) {
    selectedVendor = vendor;
    vendorController.text = "${vendor.name}";
    _vendorSearch = "";
    showVendorsList = false;
    notifyListeners();
  }

  /// Select Service Type
  void selectServiceType(ServiceTypeItem serviceType) {
    selectedServiceType = serviceType;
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

  /// Creates a new `fleet.service.type` and immediately selects it — this
  /// picker was search-only until now.
  Future<bool> createAndSelectServiceType(String name) async {
    if (isCreatingServiceType) return false;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;

    isCreatingServiceType = true;
    notifyListeners();
    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final int newId = await odooClient({
        'model': 'fleet.service.type',
        'method': 'create',
        'args': [
          {'name': trimmed, 'category': serviceCategory},
        ],
        'kwargs': {},
      });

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
      selectServiceType(newType);
      return true;
    } catch (e) {
      return false;
    } finally {
      isCreatingServiceType = false;
      notifyListeners();
    }
  }

  /// Select Driver
  void selectDriver(DriverItem driver) {
    selectedDriver = driver;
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

  /// Fetch Vehicles List
  Future<void> fetchVehiclesList() async {
    if (isVehicleLoading) return;

    try {
      isVehicleLoading = true;
      vehicleListError = false;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();

      final List<dynamic> response = await odooClient({
        'model': 'fleet.vehicle',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': [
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
          ],
        },
      });

      modelVehicleList = ModelVehicleList.fromJson(response);
    } catch (e) {
      vehicleListError = true;
    } finally {
      isVehicleLoading = false;
      notifyListeners();
    }
  }

  /// Fetch Service List
  Future<void> fetchServiceList() async {
    if (isServiceLoading) return;
    try {
      isServiceLoading = true;
      serviceListError = false;
      notifyListeners();
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final List<dynamic> response = await odooClient({
        'model': 'fleet.service.type',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': ['id', 'name', 'category'],
        },
      });
      modelServiceTypeList = ModelServiceTypeList.fromJson(response);
    } catch (e) {
      serviceListError = true;
    } finally {
      isServiceLoading = false;
      notifyListeners();
    }
  }

  /// Fetch Vendors List
  Future<void> fetchVendorsList() async {
    if (isVendorLoading) return;
    try {
      isVendorLoading = true;
      vendorListError = false;
      notifyListeners();
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final List<dynamic> response = await odooClient({
        'model': 'res.partner',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': [
            'id',
            'avatar_128',
            'write_date',
            'complete_name',
            'vat',
            'email',
            'phone',
            'user_id',
          ],
        },
      });
      modelVendorsList = ModelVendorsList.fromJson(response);
    } catch (e) {
      vendorListError = true;
    } finally {
      isVendorLoading = false;
      notifyListeners();
    }
  }

  /// Fetch Drivers List
  Future<void> fetchDriversList() async {
    if (isDriverLoading) return;
    try {
      isDriverLoading = true;
      driverListError = false;
      notifyListeners();
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final List<dynamic> response = await odooClient({
        'model': 'res.partner',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [],
          'fields': ['id', 'name', 'phone', 'email', 'avatar_128'],
        },
      });
      modelDriversList = ModelAddLogDriversList.fromJson(response);
    } catch (e) {
      driverListError = true;
    } finally {
      isDriverLoading = false;
      notifyListeners();
    }
  }

  /// Sets the log date from [MoboDateField]'s `onChanged`, writing
  /// `dateController.text` in the exact same `yyyy-MM-dd` format
  /// [chooseDate] always has — what `createServiceLog`/`updateServiceLog`
  /// send straight to Odoo as the `date` field. `null` (a cleared field)
  /// empties the controller.
  void setSelectedDate(DateTime? date) {
    if (date == null) {
      dateController.clear();
    } else {
      initialDate = date;
      dateController.text =
          "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
    }
    notifyListeners();
  }

  /// Date Picker
  Future<void> chooseDate(BuildContext context) async {
    final DateTime today = DateTime.now();
    final DateTime safeInitialDate = initialDate.isBefore(today)
        ? today
        : initialDate;
    final DateTime? pickedDate = await MoboDatePicker.show(
      context: context,
      initialDate: safeInitialDate,
      firstDate: today,
      lastDate: DateTime(2100),
    );
    if (pickedDate != null) {
      initialDate = pickedDate;
      dateController.text =
          "${pickedDate.year}-${pickedDate.month.toString().padLeft(2, '0')}-${pickedDate.day.toString().padLeft(2, '0')}";
      notifyListeners();
    }
  }

  /// Loads an existing fuel/service log into the form so it can be edited.
  /// Many2one fields come back from `read` as `[id, display_name]` (or
  /// `false` when unset) — kept as raw ids/text here rather than requiring
  /// the picker lists to already be loaded and matched by id.
  Future<void> fetchServiceLogDetails(int id) async {
    if (isLoadingDetails) return;
    try {
      isLoadingDetails = true;
      loadDetailsError = false;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final List<dynamic> response = await odooClient({
        'model': 'fleet.vehicle.log.services',
        'method': 'read',
        'args': [
          [id],
        ],
        'kwargs': {
          'fields': [
            'date',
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
      });

      if (response.isEmpty) {
        loadDetailsError = true;
        return;
      }

      final record = response.first as Map<String, dynamic>;
      logId = id;
      serviceState = record['state'] is String ? record['state'] : null;

      dateController.text = record['date']?.toString() ?? '';
      descriptionController.text = record['description'] is String
          ? record['description']
          : '';
      odometerController.text = record['odometer']?.toString() ?? '';
      notesController.text = record['notes'] is String ? record['notes'] : '';
      costController.text = record['amount']?.toString() ?? '';

      final vehicle = record['vehicle_id'];
      if (vehicle is List && vehicle.length > 1) {
        _prefilledVehicleId = vehicle[0] as int;
        vehicleController.text = vehicle[1].toString();
        _prefilledVehicleText = vehicleController.text;
      }

      final serviceType = record['service_type_id'];
      if (serviceType is List && serviceType.length > 1) {
        _prefilledServiceTypeId = serviceType[0] as int;
        serviceTypeController.text = serviceType[1].toString();
        _prefilledServiceTypeText = serviceTypeController.text;
      }

      final vendor = record['vendor_id'];
      if (vendor is List && vendor.length > 1) {
        _prefilledVendorId = vendor[0] as int;
        vendorController.text = vendor[1].toString();
      }

      final purchaser = record['purchaser_id'];
      if (purchaser is List && purchaser.length > 1) {
        _prefilledDriverId = purchaser[0] as int;
        driverController.text = purchaser[1].toString();
      }

      final purchaserEmployee = record['purchaser_employee_id'];
      if (purchaserEmployee is List && purchaserEmployee.length > 1) {
        _prefilledPurchaserEmployeeId = purchaserEmployee[0] as int;
      }
    } catch (e) {
      loadDetailsError = true;
    } finally {
      isLoadingDetails = false;
      notifyListeners();
    }
  }

  /// Loads the `state` field's own selection list (value/label pairs) once,
  /// so the statusbar always reflects whatever stages this Odoo instance
  /// actually defines instead of a hardcoded guess.
  Future<void> fetchServiceStateOptions() async {
    if (stateOptions.isNotEmpty || isStateOptionsLoading) return;
    try {
      isStateOptionsLoading = true;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final response = await odooClient({
        'model': 'fleet.vehicle.log.services',
        'method': 'fields_get',
        'args': [],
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
  Future<bool> updateServiceState(String newState) async {
    if (logId == null || isStateUpdating || newState == serviceState) {
      return false;
    }

    try {
      isStateUpdating = true;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool updated = await odooClient({
        'model': 'fleet.vehicle.log.services',
        'method': 'write',
        'args': [
          [logId],
          {'state': newState},
        ],
        'kwargs': {},
      });

      if (updated) serviceState = newState;
      return updated;
    } catch (e) {
      return false;
    } finally {
      isStateUpdating = false;
      notifyListeners();
    }
  }

  Future<bool> updateServiceLog() async {
    if (isSaveLoading || logId == null) return false;
    if (!validateRequiredFields()) {
      return false;
    }
    isSaveLoading = true;
    notifyListeners();
    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final Map<String, dynamic> values = {
        'date': dateController.text.isNotEmpty
            ? dateController.text
            : DateTime.now().toIso8601String().split('T').first,
        'description': descriptionController.text.isEmpty
            ? false
            : descriptionController.text,
        'service_type_id': selectedServiceType?.id ?? _prefilledServiceTypeId,
        'vehicle_id': selectedVehicle?.id ?? _prefilledVehicleId,
        'purchaser_id': selectedDriver?.id ?? _prefilledDriverId ?? false,
        if (hasHrFleet)
          'purchaser_employee_id':
              purchaserEmployeeId ?? _prefilledPurchaserEmployeeId ?? false,
        'vendor_id': selectedVendor?.id ?? _prefilledVendorId ?? false,
        'notes': notesController.text.isEmpty ? false : notesController.text,
        'amount': double.tryParse(costController.text) ?? 0.0,
      };

      // `odometer` is a computed field whose Odoo-side inverse method
      // raises "Emptying the odometer value of a vehicle is not allowed"
      // whenever it's written as 0/empty — so a blank/zero value here must
      // be left out of the payload entirely rather than sent as 0.0, or
      // every update to a log created without an odometer reading fails.
      final double? odometerValue = double.tryParse(odometerController.text);
      if (odometerValue != null && odometerValue > 0) {
        values['odometer'] = odometerValue;
      }

      final bool updated = await odooClient({
        'model': 'fleet.vehicle.log.services',
        'method': 'write',
        'args': [
          [logId],
          values,
        ],
        'kwargs': {},
      });
      if (updated) resetFieldForm();
      return updated;
    } catch (e) {
      log('updateServiceLog failed: $e', name: 'AddServiceFuelLogProvider');
      return false;
    } finally {
      isSaveLoading = false;
      notifyListeners();
    }
  }

  /// Create Service Log
  Future<bool> createServiceLog() async {
    if (isSaveLoading) return false;
    if (!validateRequiredFields()) {
      return false;
    }
    isSaveLoading = true;
    notifyListeners();
    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final Map<String, dynamic> values = {
        'date': dateController.text.isNotEmpty
            ? dateController.text
            : DateTime.now().toIso8601String().split('T').first,
        'description': descriptionController.text.isEmpty
            ? false
            : descriptionController.text,
        'service_type_id': selectedServiceType?.id,
        'vehicle_id': selectedVehicle?.id,
        'purchaser_id': selectedDriver?.id ?? false,
        if (hasHrFleet) 'purchaser_employee_id': purchaserEmployeeId ?? false,
        'vendor_id': selectedVendor?.id ?? false,
        'notes': notesController.text.isEmpty ? false : notesController.text,
        'amount': double.tryParse(costController.text) ?? 0.0,
        'state': 'new',
      };

      // Same rule as [updateServiceLog]: `odometer` is a computed field whose
      // Odoo-side inverse raises "Emptying the odometer value of a vehicle is
      // not allowed" for a 0/empty value, so a blank reading has to be left
      // out of the payload rather than sent as 0.0 — otherwise every log
      // created without an odometer reading fails.
      final double? odometerValue = double.tryParse(odometerController.text);
      if (odometerValue != null && odometerValue > 0) {
        values['odometer'] = odometerValue;
      }

      await odooClient({
        'model': 'fleet.vehicle.log.services',
        'method': 'create',
        'args': [values],
        'kwargs': {},
      });
      resetFieldForm();
      return true;
    } catch (e) {
      log('createServiceLog failed: $e', name: 'AddServiceFuelLogProvider');

      // Deliberately *not* resetting the form here: a failed create leaves
      // the user's input on screen so they can correct and retry, instead of
      // silently discarding everything they typed.
      return false;
    } finally {
      isSaveLoading = false;
      notifyListeners();
    }
  }

  /// Auto select Driver when Vehicle selected
  void autoSelectDriverFromVehicle(VehicleItem vehicle) {
    if (modelDriversList == null) return;
    if (vehicle.driver.id == null) return;
    try {
      final matchedDriver = modelDriversList!.records.firstWhere(
        (driver) => driver.id == vehicle.driver.id,
      );
      selectedDriver = matchedDriver;
      driverController.text = matchedDriver.name;
      _driverSearch = "";
      showDriversList = false;
    } catch (e) {
      selectedDriver = null;
      driverController.clear();
    }
  }

  /// Validate Vehicle
  void validateTypedVehicle(BuildContext context) {
    final rawText = vehicleController.text.trim();
    if (rawText.isEmpty) return;

    // Untouched prefilled value (edit mode) — trust the id already loaded
    // from the record instead of requiring Odoo's own `display_name` to
    // round-trip through the picker's own "<model> / <plate>" format, which
    // it usually won't match even though the selection is perfectly valid.
    if (selectedVehicle == null &&
        _prefilledVehicleId != null &&
        rawText == _prefilledVehicleText) {
      vehicleError = false;
      return;
    }

    final typedText = rawText.toLowerCase();
    final VehicleItem? matchedVehicle = modelVehicleList?.records
        .where(
          (v) =>
              "${v.model.name} / ${v.licensePlate}".toLowerCase() == typedText,
        )
        .cast<VehicleItem?>()
        .firstOrNull;
    if (matchedVehicle == null) {
      _prefilledVehicleId = null;
      selectedVehicle = null;
      vehicleController.clear();
      vehicleError = true;
      notifyListeners();
      try {
        final rootContext = Navigator.of(context, rootNavigator: true).context;
        CustomSnackbar.showError(
          rootContext,
          "Selected vehicle is not present",
        );
      } catch (_) {
        // A missing Navigator ancestor shouldn't stop the field itself from
        // being cleared/flagged above — the inline "Vehicle is required"
        // text still tells the user what happened.
      }
      return;
    }
    selectedVehicle = matchedVehicle;
    purchaserEmployeeId = matchedVehicle.driverEmployee.id;
    vehicleError = false;
  }

  /// Validate Service
  void validateTypedService(BuildContext context) {
    final rawText = serviceTypeController.text.trim();
    if (rawText.isEmpty) return;

    // Untouched prefilled value (edit mode) — trust the id already loaded
    // from the record rather than re-matching it against the picker list.
    if (selectedServiceType == null &&
        _prefilledServiceTypeId != null &&
        rawText == _prefilledServiceTypeText) {
      serviceError = false;
      return;
    }

    final typedText = rawText.toLowerCase();
    final ServiceTypeItem? matchedService = modelServiceTypeList?.records
        .where((s) => s.name.toLowerCase() == typedText)
        .cast<ServiceTypeItem?>()
        .firstOrNull;
    if (matchedService == null) {
      _prefilledServiceTypeId = null;
      selectedServiceType = null;
      serviceTypeController.clear();
      serviceError = true;
      notifyListeners();
      try {
        final rootContext = Navigator.of(context, rootNavigator: true).context;
        CustomSnackbar.showError(
          rootContext,
          "Selected service type is not present",
        );
      } catch (_) {
        // See validateTypedVehicle — the field is already cleared/flagged.
      }
      return;
    }
    selectedServiceType = matchedService;
    serviceError = false;
  }

  /// Reset FormField
  void resetFieldForm() {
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
    _prefilledPurchaserEmployeeId = null;
    _prefilledVehicleText = null;
    _prefilledServiceTypeText = null;
    notifyListeners();
  }

  @override
  void dispose() {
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

  /// Clear on Logout
  void clearOnLogout() {
    resetFieldForm();
    modelVehicleList = null;
    modelVendorsList = null;
    modelServiceTypeList = null;
    modelDriversList = null;
    isVehicleLoading = false;
    isServiceLoading = false;
    isVendorLoading = false;
    isDriverLoading = false;
    isSaveLoading = false;
    _vehicleSearch = "";
    _serviceTypeSearch = "";
    _vendorSearch = "";
    _driverSearch = "";
    notifyListeners();
  }
}
