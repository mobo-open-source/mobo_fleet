import 'package:flutter/material.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/utils/odoo_error_text.dart';
import 'package:mobo_projects/features/activity/amount_input.dart';
import 'package:mobo_projects/features/add_contracts/contract_terms.dart';
import 'package:mobo_projects/models/contract_cost_frequency.dart';
import 'package:mobo_projects/features/add_contracts/fetch_fleet_services_types.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart';

import 'package:mobo_projects/models/model_service_type_list.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';

/// State of the contract form: its fields, pickers and saving.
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

  /// The values the open contract had when it was loaded, so that an update
  /// sends only what the user changed.
  Map<String, dynamic> _loadedValues = {};

  /// Text of the current vehicle, type and vendor. Text that differs from it
  /// was typed without picking anything from the list.
  String _vehicleLabel = '';
  String _serviceTypeLabel = '';
  String _vendorLabel = '';

  /// True when the terms hold formatting this form can't edit without losing
  /// it, so they are only shown.
  bool termsHaveFormatting = false;

  /// Changes whenever the form starts over, so an answer still on its way for
  /// the previous contract is dropped.
  int _formToken = 0;

  String _formatDate(DateTime date) =>
      "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";

  void _onVehicleTextChanged() {
    if (vehicleTxtController.text.trim().isEmpty) {
      selectedVehicle = null;
      selectedVehicleId = null;
      _vehicleLabel = '';
      driverPurchaseTxtController.clear();
      notifyListeners();
    }
  }

  /// Vehicles matching [query], for the vehicle picker.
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

  /// Next page of [searchVehicles] results, for when the dropdown is scrolled
  /// to its end. No loading flags: those would disable the text field.
  Future<List<VehicleItem>> searchVehiclesMore(String query, int offset) async {
    final result = await FetchFleetManager.fetchVehicles(
      query: query.trim(),
      offset: offset,
    );
    return result.records;
  }

  /// Pre-selects [vehicleId] on a new log opened from a vehicle's own screen.
  Future<void> prefillVehicle(int vehicleId) async {
    final token = _formToken;
    try {
      final result = await FetchFleetManager.fetchVehicles(
        vehicleId: vehicleId,
        limit: 1,
      );
      if (token != _formToken || selectedVehicleId != null) return;
      if (result.records.isNotEmpty) selectVehicle(result.records.first);
    } catch (_) {
      // The field stays empty and the user picks the vehicle.
    }
  }

  /// Select vehicle
  void selectVehicle(VehicleItem vehicle) {
    selectedVehicle = vehicle;
    selectedVehicleId = vehicle.id;
    _vehicleLabel = vehicle.model.name;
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

  /// Whether a vehicle is chosen, the least a contract needs.
  bool get canSave => selectedVehicleId != null;

  void _onVendorTextChanged() {
    if (vendorTxtController.text.trim().isEmpty) {
      selectedDriver = null;
      selectedPartnerId = null;
      _vendorLabel = '';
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

  /// Next page of [searchPartners] results.
  Future<List<Record>> searchPartnersMore(String query, int offset) async {
    final result = await FetchedFleetDrivers.fetchDrivers(
      query: query.trim().isEmpty ? null : query.trim(),
      limit: 20,
      offset: offset,
    );
    return result.records;
  }

  /// Select Partner
  void selectPartner(Record driver) {
    selectedDriver = driver;
    selectedPartnerId = driver.id;
    _vendorLabel = driver.completeName ?? '-';
    vendorTxtController.text = _vendorLabel;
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

  /// Next page of [searchServiceTypes] results (same category filter).
  Future<List<ServiceTypeItem>> searchServiceTypesMore(
    String query,
    int offset,
  ) async {
    final result = await FetchFleetServicesTypes.fetchServiceTypes(
      query: query,
      category: contract,
      offset: offset,
    );
    return result.records;
  }

  /// Select Service type
  void selectServiceType(ServiceTypeItem item) {
    selectedServiceType = item;
    selectedServiceTypeId = item.id;
    _serviceTypeLabel = item.name;
    includedServiceTypeTxtController.text = item.name;
    notifyListeners();
  }

  bool isCreatingServiceType = false;

  /// Creates a new `fleet.service.type` (category `'contract'`, matching
  /// [searchServiceTypes]'s own filter — otherwise the new type would be
  /// invisible to this exact picker) and immediately selects it. When Odoo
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
          {'name': trimmed, 'category': contract},
        ],
        'kwargs': {},
      });
      final int newId = created is List ? created.first as int : created as int;

      if (token == _formToken) {
        selectServiceType(
          ServiceTypeItem(id: newId, name: trimmed, category: contract),
        );
      }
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

  void onServiceTypeTextChanged() {
    if (includedServiceTypeTxtController.text.trim().isEmpty) {
      selectedServiceType = null;
      selectedServiceTypeId = null;
      _serviceTypeLabel = '';
      notifyListeners();
    }
  }

  /// Fills a new contract's start with today and its expiration with a year
  /// later. Odoo gives a contract without an end date that same year, so it
  /// is shown here, where it can be changed or cleared.
  void setDefaultDates() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    if (contractStartDateTxtController.text.isEmpty) {
      setDate(contractStartDateTxtController, start);
    }
    if (contractExpirationTxtController.text.isEmpty) {
      setDate(
        contractExpirationTxtController,
        DateTime(start.year + 1, start.month, start.day),
      );
    }
  }

  /// Why the last action failed, ready to show. Null when nothing needs to be
  /// said, such as after the user switched account while it was running.
  String? saveErrorMessage;

  /// Id of the record the last successful [createContractLog] made, so the
  /// page can attach files picked before it existed.
  int? createdLogId;

  /// The form as Odoo field values. Call [_formProblem] first: an amount that
  /// can't be read is not reported here.
  ///
  /// `purchaser_id` is deliberately absent: it is a related field on the
  /// vehicle's driver, so writing it would reassign the vehicle.
  Map<String, dynamic> _formValues() {
    dynamic orFalse(String text) => text.trim().isEmpty ? false : text.trim();
    dynamic date(TextEditingController controller) =>
        orFalse(formatOdooDate(controller));

    return {
      'vehicle_id': selectedVehicleId,
      'start_date': date(contractStartDateTxtController),
      'expiration_date': date(contractExpirationTxtController),
      'date': date(costDateTxtController),
      'ins_ref': orFalse(referenceTxtController.text),
      'cost_subtype_id': selectedServiceTypeId ?? false,
      'insurer_id': selectedPartnerId ?? false,
      'amount': AmountInput.parse(activationCostTxtController.text) ?? 0.0,
      'cost_generated':
          AmountInput.parse(recurringCostTxtController.text) ?? 0.0,
      'cost_frequency': costFrequency,
      'notes': ContractTerms.toOdoo(termsConditionsTxtController.text),
    };
  }

  /// What the user has to correct before the form can be saved, or null.
  String? _formProblem() {
    if (selectedVehicleId == null) return 'Please select a vehicle.';

    bool notPicked(TextEditingController controller, String label) =>
        controller.text.trim().isNotEmpty &&
        controller.text.trim() != label.trim();
    String choose(String field) =>
        '$field: please choose it from the list, or clear the field.';

    if (notPicked(vehicleTxtController, _vehicleLabel)) {
      return 'Vehicle: please choose it from the list.';
    }
    if (notPicked(includedServiceTypeTxtController, _serviceTypeLabel)) {
      return choose('Type');
    }
    if (notPicked(vendorTxtController, _vendorLabel)) return choose('Vendor');

    if (isExpirationBeforeStart) return _expirationBeforeStartMessage;

    return AmountInput.problem(
          'Activation Cost',
          activationCostTxtController.text,
        ) ??
        AmountInput.problem('Recurring Cost', recurringCostTxtController.text);
  }

  /// Creates the contract. Returns false when the form needs a correction or
  /// Odoo refused it; [saveErrorMessage] says why.
  Future<bool> createContractLog() async {
    if (isSaveLoading) return false;
    createdLogId = null;
    saveErrorMessage = _formProblem();
    if (saveErrorMessage == null &&
        selectedDateFor(contractStartDateTxtController) == null) {
      saveErrorMessage = 'Please select the Contract Start Date.';
    }
    if (saveErrorMessage != null) {
      notifyListeners();
      return false;
    }
    isSaveLoading = true;
    notifyListeners();

    /// Fields left blank are not sent, except the expiration date: Odoo fills
    /// that one in by itself unless it is told to leave it empty.
    final payload = _formValues()
      ..removeWhere(
        (field, value) => value == false && field != 'expiration_date',
      );

    try {
      final created = await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.log.contract',
        'method': 'create',
        'args': [payload],
        'kwargs': {
          /// Odoo takes the contract's Responsible from the manager of this
          /// vehicle, as when a contract is added from the vehicle's page.
          'context': {'active_id': selectedVehicleId},
        },
      });
      createdLogId = created is int
          ? created
          : (created is List && created.isNotEmpty
                ? created.first as int
                : null);

      /// The form is NOT cleared here: the page is still showing it while it
      /// uploads attachments and refreshes the list, and wiping the fields
      /// under the user (and under the search fields, which reopen their
      /// lists when cleared) looked like the data vanishing. The page resets
      /// the form the next time it opens.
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

  /// The date picked for [controller] as Odoo expects it, or an empty string.
  String formatOdooDate(TextEditingController controller) {
    final date = _selectedDates[controller];
    return date == null ? '' : _formatDate(date);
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
    final token = ++_formToken;
    isLoadingDetails = true;
    loadDetailsError = false;
    notifyListeners();

    try {
      final List<dynamic> response = await OdooSessionManager.callKwWithCompany(
        {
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
        },
      );
      if (token != _formToken) return;

      if (response.isEmpty) {
        loadDetailsError = true;
        return;
      }

      _fillForm(response.first as Map<String, dynamic>);
      _loadedValues = _formValues();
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

  void _fillForm(Map<String, dynamic> record) {
    String text(String field) =>
        record[field] is String ? record[field] as String : '';

    contractState = record['state'] is String ? record['state'] : null;
    referenceTxtController.text = text('ins_ref');
    _setDateField(contractStartDateTxtController, record['start_date']);
    _setDateField(contractExpirationTxtController, record['expiration_date']);
    _setDateField(costDateTxtController, record['date']);
    activationCostTxtController.text = record['amount']?.toString() ?? '';
    recurringCostTxtController.text =
        record['cost_generated']?.toString() ?? '';
    costFrequency = record['cost_frequency'] is String
        ? record['cost_frequency']
        : ContractCostFrequency.defaultValue;

    final terms = ContractTerms.fromOdoo(record['notes']);
    termsConditionsTxtController.text = terms.text;
    termsHaveFormatting = terms.hasFormatting;

    final vehicle = record['vehicle_id'];
    if (vehicle is List && vehicle.length > 1) {
      selectedVehicleId = vehicle[0] as int;
      _vehicleLabel = vehicle[1].toString();
      vehicleTxtController.text = _vehicleLabel;
    }

    final serviceType = record['cost_subtype_id'];
    if (serviceType is List && serviceType.length > 1) {
      selectedServiceTypeId = serviceType[0] as int;
      _serviceTypeLabel = serviceType[1].toString();
      includedServiceTypeTxtController.text = _serviceTypeLabel;
    }

    final insurer = record['insurer_id'];
    if (insurer is List && insurer.length > 1) {
      selectedPartnerId = insurer[0] as int;
      _vendorLabel = insurer[1].toString();
      vendorTxtController.text = _vendorLabel;
    }

    final purchaser = record['purchaser_id'];
    if (purchaser is List && purchaser.length > 1) {
      driverPurchaseTxtController.text = purchaser[1].toString();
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

      final response = await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.log.contract',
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

  /// Moves the contract being edited to a different `state` — the mobile
  /// equivalent of clicking a stage on Odoo's own statusbar widget. When Odoo
  /// refuses it, [saveErrorMessage] says why.
  Future<bool> updateContractState(String newState) async {
    if (logId == null || isStateUpdating || newState == contractState) {
      return false;
    }

    final token = _formToken;
    saveErrorMessage = null;
    isStateUpdating = true;
    notifyListeners();
    try {
      await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.log.contract',
        'method': 'write',
        'args': [
          [logId],
          {'state': newState},
        ],
        'kwargs': {},
      });

      if (token == _formToken) contractState = newState;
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

  /// Saves what the user changed on the open contract, and nothing else: Odoo
  /// recomputes the status and moves the renewal reminder whenever it is sent
  /// the dates. Returns false when the form needs a correction or Odoo refused
  /// it; [saveErrorMessage] says why.
  Future<bool> updateContractLog() async {
    if (isSaveLoading || logId == null) return false;
    saveErrorMessage = _formProblem();
    if (saveErrorMessage != null) {
      notifyListeners();
      return false;
    }

    final payload = _formValues()
      ..removeWhere((field, value) => value == _loadedValues[field]);
    if (termsHaveFormatting) payload.remove('notes');
    if (payload.isEmpty) return true;

    isSaveLoading = true;
    notifyListeners();
    try {
      await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.log.contract',
        'method': 'write',
        'args': [
          [logId],
          payload,
        ],
        'kwargs': {},
      });
      // Not cleared here — see [createContractLog]; the next open resets.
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

  /// Empties the form for the next contract.
  void resetData() {
    _formToken++;
    isLoadingDetails = false;
    _loadedValues = {};
    termsHaveFormatting = false;
    saveErrorMessage = null;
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

    /// Moving the start date past an already-chosen expiration would leave
    /// the contract ending before it begins, so drop the stale expiration.
    if (identical(controller, contractStartDateTxtController) &&
        isExpirationBeforeStart) {
      _selectedDates.remove(contractExpirationTxtController);
      contractExpirationTxtController.text = '';
    }
    notifyListeners();
  }

  /// True when both dates are set and the expiration falls before the start.
  bool get isExpirationBeforeStart {
    final start = _selectedDates[contractStartDateTxtController];
    final end = _selectedDates[contractExpirationTxtController];
    if (start == null || end == null) return false;
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    return e.isBefore(s);
  }

  static const String _expirationBeforeStartMessage =
      'Contract Expiration Date cannot be before the Contract Start Date.';

  void setSelectedActivityLog(int index) {
    selectedActivityIndex = index;
    notifyListeners();
  }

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

  /// Forgets everything of the account being left.
  void clearOnLogout() {
    resetData();
    stateOptions = [];
    isSaveLoading = false;
    _isVehicleLoading = false;
    _isVendorLoading = false;
    _isServiceTypeLoading = false;
    notifyListeners();
  }
}
