import 'package:flutter/material.dart';
import 'package:mobo_projects/models/contract_cost_frequency.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:mobo_projects/features/add_contracts/fetch_fleet_services_types.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart';

import 'package:mobo_projects/models/model_service_type_list.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/core/widgets/mobo_date_picker.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';

class AddContractsLogProvider extends ChangeNotifier {
  AddContractsLogProvider() {
    includedServiceTypeTxtController.addListener(onServiceTypeTextChanged);
    vendorTxtController.addListener(_onVendorTextChanged);
    vehicleTxtController.addListener(_onVehicleTextChanged);
  }

  static const contract = 'contract';

  final TextEditingController referenceTxtController = TextEditingController();
  final TextEditingController contractStartDateTxtController =
      TextEditingController();
  final TextEditingController includedServiceTypeTxtController =
      TextEditingController();
  final TextEditingController contractExpirationTxtController =
      TextEditingController();
  final TextEditingController vendorTxtController = TextEditingController();
  final TextEditingController termsConditionsTxtController =
      TextEditingController();
  final TextEditingController activationCostTxtController =
      TextEditingController();

  /// Recurring cost frequency (`cost_frequency`). Odoo requires it, so it
  /// always holds a value; new contracts start on Odoo's own default.
  String costFrequency = ContractCostFrequency.defaultValue;

  void setCostFrequency(String value) {
    if (costFrequency == value) return;
    costFrequency = value;
    notifyListeners();
  }

  final TextEditingController recurringCostTxtController =
      TextEditingController();
  final TextEditingController costDateTxtController = TextEditingController();
  final TextEditingController vehicleTxtController = TextEditingController();
  final TextEditingController driverPurchaseTxtController =
      TextEditingController();

  VehicleItem? selectedVehicle;
  ServiceTypeItem? selectedServiceType;

  int? selectedVehicleId;
  int selectedActivityIndex = 0;
  int? selectedPartnerId;
  int? selectedServiceTypeId;

  Record? selectedDriver;

  bool _isVehicleLoading = false;
  bool get isVehicleLoading => _isVehicleLoading;

  bool _isVendorLoading = false;
  bool get isVendorLoading => _isVendorLoading;

  bool isSaveLoading = false;

  bool _isServiceTypeLoading = false;
  bool get isServiceTypeLoading => _isServiceTypeLoading;

  /// Non-null while editing an existing `fleet.vehicle.log.contract` record
  /// — null means the form is in create mode. Cleared by [resetData], since
  /// this provider is a single app-wide instance shared by every open of
  /// this page (see main.dart).
  int? logId;
  bool get isEditMode => logId != null;
  bool isLoadingDetails = false;
  bool loadDetailsError = false;

  /// Raw `state` value of the record being edited (e.g. `open`), driving the
  /// statusbar in [AddContractsLogPage] — mirrors Odoo's own statusbar widget
  /// on the contract form.
  String? contractState;

  /// `[value, label]` pairs from the model's own `state` selection field —
  /// fetched once via `fields_get` so the bar's segments/labels always match
  /// whatever this Odoo instance actually defines, instead of guessing them.
  List<List<dynamic>> stateOptions = [];
  bool isStateOptionsLoading = false;
  bool isStateUpdating = false;

  final Map<TextEditingController, DateTime> _selectedDates = {};

  String _formatDate(DateTime date) =>
      "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";

  void _onVehicleTextChanged() {
    if (vehicleTxtController.text.trim().isEmpty) {
      selectedVehicle = null;
      selectedVehicleId = null;
      driverPurchaseTxtController.clear();
      notifyListeners();
    }
  }

  // Fetch Vehicle according to search
  Future<List<VehicleItem>> searchVehicles(String query) async {
    _isVehicleLoading = true;
    notifyListeners();
    try {
      final result = await FetchFleetManager.fetchVehicles(query: query.trim());
      return result.records;
    } finally {
      _isVehicleLoading = false;
      notifyListeners();
    }
  }

  /// Select vehicle
  void selectVehicle(VehicleItem vehicle) {
    selectedVehicle = vehicle;
    selectedVehicleId = vehicle.id;
    vehicleTxtController.text = vehicle.model.name;

    /// Display only — Odoo's `purchaser_id` is
    /// `related='vehicle_id.driver_id'`, so the driver follows the vehicle and
    /// is never part of what this form writes.
    ///
    /// It mirrors `driver_id` (a `res.partner`), *not* `driver_employee_id`:
    /// the employee link only exists when `hr_fleet` is installed — and
    /// `FetchFleetManager.fetchVehicles` only even requests that field then —
    /// so reading it left this box blank on every plain Fleet database, and
    /// showed the wrong person's name on the rest.
    final driver = vehicle.driver;
    driverPurchaseTxtController.text = driver.id != null ? driver.name : '';
    notifyListeners();
  }

  /// Clear Vehicle
  void clearVehicle() {
    selectedVehicle = null;
    selectedVehicleId = null;
    vehicleTxtController.clear();
    driverPurchaseTxtController.clear();
    notifyListeners();
  }

  bool get canSave {
    return selectedVehicleId != null;
  }

  /// Vehicle Validation
  bool validateVehicle(BuildContext context) {
    if (selectedVehicleId == null) {
      CustomSnackbar.showError(context, 'Please select a valid vehicle');
      return false;
    }
    return true;
  }

  void _onVendorTextChanged() {
    if (vendorTxtController.text.trim().isEmpty) {
      selectedDriver = null;
      selectedPartnerId = null;
      notifyListeners();
    }
  }

  /// Search Partner
  Future<List<Record>> searchPartners(String query) async {
    _isVendorLoading = true;
    try {
      final result = await FetchedFleetDrivers.fetchDrivers(
        query: query.trim().isEmpty ? null : query.trim(),
        limit: 20,
      );
      return result.records;
    } finally {
      _isVendorLoading = false;
      notifyListeners();
    }
  }

  /// Select Partner
  void selectPartner(Record driver) {
    selectedDriver = driver;
    selectedPartnerId = driver.id;
    vendorTxtController.text = driver.completeName ?? '';
    notifyListeners();
  }

  // Search Service Types
  Future<List<ServiceTypeItem>> searchServiceTypes(String query) async {
    _isServiceTypeLoading = true;

    try {
      final result = await FetchFleetServicesTypes.fetchServiceTypes(
        query: query,
        category: contract,
      );
      return result.records;
    } finally {
      _isServiceTypeLoading = false;
      notifyListeners();
    }
  }

  /// Select Service type
  void selectServiceType(ServiceTypeItem item) {
    selectedServiceType = item;
    selectedServiceTypeId = item.id;
    includedServiceTypeTxtController.text = item.name;
    notifyListeners();
  }

  bool isCreatingServiceType = false;

  /// Creates a new `fleet.service.type` (category `'contract'`, matching
  /// [searchServiceTypes]'s own filter — otherwise the new type would be
  /// invisible to this exact picker) and immediately selects it.
  Future<bool> createAndSelectServiceType(String name) async {
    if (isCreatingServiceType) return false;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;

    isCreatingServiceType = true;
    notifyListeners();
    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final dynamic created = await odooClient({
        'model': 'fleet.service.type',
        'method': 'create',
        'args': [
          {'name': trimmed, 'category': contract},
        ],
        'kwargs': {},
      });
      final int newId = created is List ? created.first as int : created as int;

      selectServiceType(
        ServiceTypeItem(id: newId, name: trimmed, category: contract),
      );
      return true;
    } catch (e) {
      return false;
    } finally {
      isCreatingServiceType = false;
      notifyListeners();
    }
  }

  void onServiceTypeTextChanged() {
    if (includedServiceTypeTxtController.text.trim().isEmpty) {
      selectedServiceType = null;
      selectedServiceTypeId = null;
      notifyListeners();
    }
  }

  /// Default set today's Date
  void setTodayDateIfEmpty(TextEditingController controller) {
    if (controller.text.isEmpty) {
      final today = DateTime.now();
      _selectedDates[controller] = today;
      controller.text = _formatDate(today);
      notifyListeners();
    }
  }

  /// Message from the last failed create/update, so an Odoo refusal (access
  /// rights, a required field, a multi-company rule) reaches the user instead
  /// of collapsing into a bare "Failed to update contract log" — the generic
  /// message is what made this class of bug invisible in the first place.
  String? saveErrorMessage;

  String _describeSaveError(Object e) {
    final raw = e is OdooException ? e.message : e.toString();
    final cleaned = raw
        .replaceAll(RegExp(r'^OdooException:\s*'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'Unknown error';
    return cleaned.length > 200 ? '${cleaned.substring(0, 200)}…' : cleaned;
  }

  /// Id of the record the last successful [createContractLog] made, so the
  /// page can attach files picked before it existed.
  int? createdLogId;

  /// Function to create Contract Log
  Future<bool> createContractLog() async {
    if (isSaveLoading) return false;
    saveErrorMessage = null;

    if (selectedVehicleId == null) {
      return false;
    }
    isSaveLoading = true;
    notifyListeners();

    final Map<String, dynamic> payload = {
      'vehicle_id': selectedVehicleId,
      'start_date': formatOdooDate(contractStartDateTxtController),
    };

    if (referenceTxtController.text.trim().isNotEmpty) {
      payload['ins_ref'] = referenceTxtController.text.trim();
    }

    if (selectedServiceTypeId != null) {
      payload['cost_subtype_id'] = selectedServiceTypeId;
      payload['service_ids'] = [
        [
          6,
          0,
          [selectedServiceTypeId],
        ],
      ];
    }

    if (selectedPartnerId != null) {
      payload['insurer_id'] = selectedPartnerId;
    }

    final expDate = formatOdooDate(contractExpirationTxtController);
    if (expDate.isNotEmpty) {
      payload['expiration_date'] = expDate;
    }

    final costDateStr = formatOdooDate(costDateTxtController);
    if (costDateStr.isNotEmpty) {
      payload['date'] = costDateStr;
    }

    payload['amount'] =
        double.tryParse(activationCostTxtController.text) ?? 0.0;

    payload['cost_generated'] =
        double.tryParse(recurringCostTxtController.text) ?? 0.0;
    payload['cost_frequency'] = costFrequency;

    if (termsConditionsTxtController.text.trim().isNotEmpty) {
      payload['notes'] = termsConditionsTxtController.text.trim();
    }

    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final created = await odooClient({
        'model': 'fleet.vehicle.log.contract',
        'method': 'create',
        'args': [payload],
        'kwargs': {},
      });
      createdLogId = created is int
          ? created
          : (created is List && created.isNotEmpty
                ? created.first as int
                : null);
      resetData();
      return true;
    } catch (e) {
      saveErrorMessage = _describeSaveError(e);
      return false;
    } finally {
      isSaveLoading = false;
      notifyListeners();
    }
  }

  ///Format Odoo Date
  String formatOdooDate(TextEditingController controller) {
    final d = _selectedDates[controller];
    if (d == null) return '';
    return "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";
  }

  /// Fills a date controller from an Odoo `YYYY-MM-DD` string, keeping
  /// [_selectedDates] in sync — [formatOdooDate] reads from that map, not
  /// the controller's text, so a date pre-filled without it would save as
  /// empty the moment the user doesn't touch that field.
  void _setDateField(TextEditingController controller, dynamic value) {
    if (value is! String || value.isEmpty) return;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return;
    _selectedDates[controller] = parsed;
    controller.text = _formatDate(parsed);
  }

  /// Loads an existing contract log into the form so it can be edited.
  /// Many2one fields come back from `read` as `[id, display_name]` (or
  /// `false` when unset).
  Future<void> fetchContractLogDetails(int id) async {
    if (isLoadingDetails) return;
    try {
      isLoadingDetails = true;
      loadDetailsError = false;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final List<dynamic> response = await odooClient({
        'model': 'fleet.vehicle.log.contract',
        'method': 'read',
        'args': [
          [id],
        ],
        'kwargs': {
          'fields': [
            'ins_ref',
            'start_date',
            'cost_subtype_id',
            'insurer_id',
            'purchaser_id',
            'expiration_date',
            'date',
            'amount',
            'cost_generated',
            'cost_frequency',
            'notes',
            'vehicle_id',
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
      contractState = record['state'] is String ? record['state'] : null;

      referenceTxtController.text = record['ins_ref'] is String
          ? record['ins_ref']
          : '';
      _setDateField(contractStartDateTxtController, record['start_date']);
      _setDateField(contractExpirationTxtController, record['expiration_date']);
      _setDateField(costDateTxtController, record['date']);
      activationCostTxtController.text = record['amount']?.toString() ?? '';
      recurringCostTxtController.text =
          record['cost_generated']?.toString() ?? '';
      costFrequency = record['cost_frequency'] is String
          ? record['cost_frequency']
          : ContractCostFrequency.defaultValue;
      termsConditionsTxtController.text = record['notes'] is String
          ? record['notes']
          : '';

      final vehicle = record['vehicle_id'];
      if (vehicle is List && vehicle.length > 1) {
        selectedVehicleId = vehicle[0] as int;
        vehicleTxtController.text = vehicle[1].toString();
      }

      final serviceType = record['cost_subtype_id'];
      if (serviceType is List && serviceType.length > 1) {
        selectedServiceTypeId = serviceType[0] as int;
        includedServiceTypeTxtController.text = serviceType[1].toString();
      }

      final insurer = record['insurer_id'];
      if (insurer is List && insurer.length > 1) {
        selectedPartnerId = insurer[0] as int;
        vendorTxtController.text = insurer[1].toString();
      }

      final purchaser = record['purchaser_id'];
      if (purchaser is List && purchaser.length > 1) {
        driverPurchaseTxtController.text = purchaser[1].toString();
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
  /// actually defines instead of a hardcoded guess — same idea as
  /// `FetchFleetManager.fetchFuelTypesRaw`.
  Future<void> fetchContractStateOptions() async {
    if (stateOptions.isNotEmpty || isStateOptionsLoading) return;
    try {
      isStateOptionsLoading = true;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final response = await odooClient({
        'model': 'fleet.vehicle.log.contract',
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

  /// Moves the contract being edited to a different `state` — the mobile
  /// equivalent of clicking a stage on Odoo's own statusbar widget.
  Future<bool> updateContractState(String newState) async {
    if (logId == null || isStateUpdating || newState == contractState) {
      return false;
    }

    try {
      isStateUpdating = true;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool updated = await odooClient({
        'model': 'fleet.vehicle.log.contract',
        'method': 'write',
        'args': [
          [logId],
          {'state': newState},
        ],
        'kwargs': {},
      });

      if (updated) contractState = newState;
      return updated;
    } catch (e) {
      return false;
    } finally {
      isStateUpdating = false;
      notifyListeners();
    }
  }

  /// Function to update an existing Contract Log
  Future<bool> updateContractLog() async {
    if (isSaveLoading || logId == null) return false;
    if (selectedVehicleId == null) return false;
    saveErrorMessage = null;

    isSaveLoading = true;
    notifyListeners();

    final Map<String, dynamic> payload = {
      'vehicle_id': selectedVehicleId,
      'start_date': formatOdooDate(contractStartDateTxtController),
      'ins_ref': referenceTxtController.text.trim().isEmpty
          ? false
          : referenceTxtController.text.trim(),
      'cost_subtype_id': selectedServiceTypeId ?? false,
      'insurer_id': selectedPartnerId ?? false,

      /// `purchaser_id` is deliberately absent: Odoo defines it as
      /// `related='vehicle_id.driver_id'`, and a related field without
      /// `readonly=True` gets an inverse — so writing it does not update the
      /// contract, it reassigns the *vehicle's* driver. Sending `false` (the
      /// old behaviour whenever no driver was loaded) wiped that driver
      /// outright. The driver follows the vehicle; Odoo derives it.
      'amount': double.tryParse(activationCostTxtController.text) ?? 0.0,
      'cost_generated': double.tryParse(recurringCostTxtController.text) ?? 0.0,
      'cost_frequency': costFrequency,
      'notes': termsConditionsTxtController.text.trim().isEmpty
          ? false
          : termsConditionsTxtController.text.trim(),
    };

    if (selectedServiceTypeId != null) {
      payload['service_ids'] = [
        [
          6,
          0,
          [selectedServiceTypeId],
        ],
      ];
    }

    final expDate = formatOdooDate(contractExpirationTxtController);
    payload['expiration_date'] = expDate.isNotEmpty ? expDate : false;

    final costDateStr = formatOdooDate(costDateTxtController);
    payload['date'] = costDateStr.isNotEmpty ? costDateStr : false;

    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool updated = await odooClient({
        'model': 'fleet.vehicle.log.contract',
        'method': 'write',
        'args': [
          [logId],
          payload,
        ],
        'kwargs': {},
      });
      if (updated) resetData();
      return updated;
    } catch (e) {
      saveErrorMessage = _describeSaveError(e);
      return false;
    } finally {
      isSaveLoading = false;
      notifyListeners();
    }
  }

  void resetData() {
    referenceTxtController.clear();
    contractStartDateTxtController.clear();
    contractExpirationTxtController.clear();
    includedServiceTypeTxtController.clear();
    vendorTxtController.clear();
    activationCostTxtController.clear();
    recurringCostTxtController.clear();
    costFrequency = ContractCostFrequency.defaultValue;
    costDateTxtController.clear();
    termsConditionsTxtController.clear();
    vehicleTxtController.clear();
    driverPurchaseTxtController.clear();
    selectedVehicle = null;
    selectedVehicleId = null;
    selectedServiceType = null;
    selectedServiceTypeId = null;
    selectedDriver = null;
    selectedPartnerId = null;
    _selectedDates.clear();
    selectedActivityIndex = 0;
    logId = null;
    loadDetailsError = false;
    contractState = null;
    notifyListeners();
  }

  /// Date Picker
  Future<void> chooseDate(
    BuildContext context,
    TextEditingController controller,
  ) async {
    final today = DateTime.now();
    final initialDate = _selectedDates[controller] ?? today;

    final pickedDate = await MoboDatePicker.show(
      context: context,
      initialDate: initialDate.isBefore(today) ? today : initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (pickedDate != null) {
      _selectedDates[controller] = pickedDate;
      controller.text = _formatDate(pickedDate);
      notifyListeners();
    }
  }

  /// The source of truth `MoboDateField` reads/writes through — `.text` is
  /// just a display copy kept in sync here, while [formatOdooDate] (what the
  /// save payload actually sends) reads from [_selectedDates]. Writing only
  /// `.text` from a date field would leave this map stale and silently send
  /// an empty date to Odoo.
  DateTime? selectedDateFor(TextEditingController controller) =>
      _selectedDates[controller];

  void setDate(TextEditingController controller, DateTime? date) {
    if (date == null) {
      _selectedDates.remove(controller);
      controller.text = '';
    } else {
      _selectedDates[controller] = date;
      controller.text = _formatDate(date);
    }
    notifyListeners();
  }

  void setSelectedActivityLog(int index) {
    selectedActivityIndex = index;
    notifyListeners();
  }

  /// dispose
  @override
  void dispose() {
    referenceTxtController.dispose();
    contractStartDateTxtController.dispose();
    includedServiceTypeTxtController.dispose();
    vendorTxtController.dispose();
    contractExpirationTxtController.dispose();
    termsConditionsTxtController.dispose();
    activationCostTxtController.dispose();
    recurringCostTxtController.dispose();
    costDateTxtController.dispose();
    vehicleTxtController.dispose();
    driverPurchaseTxtController.dispose();
    super.dispose();
  }

  /// Clear on Logout
  void clearOnLogout() {
    resetData();
    isSaveLoading = false;
    _isVehicleLoading = false;
    _isVendorLoading = false;
    _isServiceTypeLoading = false;
    notifyListeners();
  }
}
