import 'package:flutter/material.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/core/utils/odoo_error_text.dart';
import 'package:mobo_projects/features/activity/amount_input.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart'
    as drivers;
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';

/// State of the odometer form: its fields, pickers and saving.
class AddOdometerLogProvider extends ChangeNotifier {
  /// Why the last save failed, ready to show. Null when nothing needs to be
  /// said, such as after the user switched account while it was running.
  String? saveErrorMessage;

  final TextEditingController dateController = TextEditingController();
  final TextEditingController vehicleController = TextEditingController();
  final TextEditingController driverController = TextEditingController();
  final TextEditingController odometerController = TextEditingController();

  VehicleItem? selectedVehicle;
  drivers.Record? selectedDriver;

  int? selectedVehicleId;
  int? selectedDriverId;

  /// The values the open log had when it was loaded, so that an update sends
  /// only what the user changed.
  Map<String, dynamic> _loadedValues = {};

  /// Text of the current vehicle and driver. Text that differs from it was
  /// typed without picking anything from the list.
  String _vehicleLabel = '';
  String _driverLabel = '';

  /// Changes whenever the form starts over, so an answer still on its way for
  /// the previous log is dropped.
  int _formToken = 0;

  /// Whether a reading keeps its own driver on this server, null while not
  /// known.
  ///
  /// It does since Odoo 19. Before, the field only passes on the vehicle's
  /// driver, and writing it would give the vehicle to somebody else.
  bool? _logHasOwnDriver;

  /// Whether the driver can be chosen here. Otherwise it is only shown.
  bool get canChooseDriver => _logHasOwnDriver ?? false;

  /// Non-null while editing an existing `fleet.vehicle.odometer` record —
  /// null means the form is in create mode. Set by [fetchOdometerLogDetails]
  /// and cleared by [resetData], since this provider is a single app-wide
  /// instance shared by every open of this page (see main.dart), not
  /// recreated per navigation.
  int? logId;
  bool get isEditMode => logId != null;

  bool _isVehicleLoading = false;
  bool _isDriverLoading = false;
  bool isSaveLoading = false;
  bool isLoadingDetails = false;
  bool loadDetailsError = false;

  bool get isVehicleLoading => _isVehicleLoading;
  bool get isDriverLoading => _isDriverLoading;

  /// Whether the required fields are filled in. A log that already has no date
  /// in Odoo can still be edited.
  bool get canSave =>
      selectedVehicleId != null &&
      (isEditMode || dateController.text.isNotEmpty);

  AddOdometerLogProvider() {
    vehicleController.addListener(_onVehicleTextChanged);
    driverController.addListener(_onDriverTextChanged);
  }

  void _onVehicleTextChanged() {
    if (vehicleController.text.trim().isEmpty) {
      selectedVehicle = null;
      selectedVehicleId = null;
      _vehicleLabel = '';
      notifyListeners();
    }
  }

  void _onDriverTextChanged() {
    if (driverController.text.trim().isEmpty) {
      selectedDriver = null;
      selectedDriverId = null;
      _driverLabel = '';
      notifyListeners();
    }
  }

  /// Asks the server whether a reading has a driver of its own (see
  /// [canChooseDriver]). Not known when the question fails, and asked again
  /// the next time the form opens.
  Future<void> checkDriverField() async {
    if (_logHasOwnDriver != null) return;
    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.odometer',
        'method': 'fields_get',
        'args': [
          ['driver_id'],
        ],
        'kwargs': {
          'attributes': ['store'],
        },
      });
      final field = result is Map ? result['driver_id'] : null;
      if (field is Map && field['store'] is bool) {
        _logHasOwnDriver = field['store'] as bool;
        notifyListeners();
      }
    } catch (_) {
      // The driver stays read-only, which is safe on every version.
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

  /// Next page of [searchDrivers] results.
  Future<List<drivers.Record>> searchDriversMore(
    String query,
    int offset,
  ) async {
    final result = await drivers.FetchedFleetDrivers.fetchDrivers(
      query: query.trim(),
      offset: offset,
    );
    return result.records;
  }

  /// Contacts matching [query], for the driver picker.
  Future<List<drivers.Record>> searchDrivers(String query) async {
    _isDriverLoading = true;
    notifyListeners();
    try {
      final result = await drivers.FetchedFleetDrivers.fetchDrivers(
        query: query.trim(),
      );
      return result.records;
    } finally {
      _isDriverLoading = false;
      notifyListeners();
    }
  }

  /// Loads an existing odometer log into the form so it can be edited.
  /// `vehicle_id`/`driver_id` come back from `read` as `[id, display_name]`
  /// (or `false` when unset), so this needs no extra round trip to resolve
  /// the picker labels.
  Future<void> fetchOdometerLogDetails(int id) async {
    final token = ++_formToken;
    isLoadingDetails = true;
    loadDetailsError = false;
    notifyListeners();
    try {
      final List<dynamic> response = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'fleet.vehicle.odometer',
          'method': 'read',
          'args': [
            [id],
          ],
          'kwargs': {
            'fields': ['vehicle_id', 'date', 'value', 'driver_id'],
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
    final vehicle = record['vehicle_id'];
    if (vehicle is List && vehicle.length > 1) {
      selectedVehicleId = vehicle[0] as int;
      _vehicleLabel = vehicle[1].toString();
      vehicleController.text = _vehicleLabel;
    }

    dateController.text = record['date'] is String ? record['date'] : '';
    odometerController.text = record['value']?.toString() ?? '';

    final driver = record['driver_id'];
    if (driver is List && driver.length > 1) {
      selectedDriverId = driver[0] as int;
      _driverLabel = driver[1].toString();
      driverController.text = _driverLabel;
    }
  }

  /// The form as Odoo field values. Call [_formProblem] first: a reading that
  /// can't be read as a number is not reported here.
  ///
  /// `driver_employee_id` is left out: Odoo derives it from the driver.
  Map<String, dynamic> _formValues() => {
    'vehicle_id': selectedVehicleId ?? false,
    'date': dateController.text.isEmpty ? false : dateController.text,
    'value': AmountInput.parse(odometerController.text) ?? 0.0,
    'driver_id': selectedDriverId ?? false,
  };

  /// What the user has to correct before the form can be saved, or null.
  String? _formProblem() {
    if (selectedVehicleId == null) return 'Please select a vehicle.';
    if (!isEditMode && dateController.text.isEmpty) {
      return 'Please select the date.';
    }

    bool notPicked(TextEditingController controller, String label) =>
        controller.text.trim().isNotEmpty &&
        controller.text.trim() != label.trim();
    if (notPicked(vehicleController, _vehicleLabel)) {
      return 'Vehicle: please choose it from the list.';
    }
    if (canChooseDriver && notPicked(driverController, _driverLabel)) {
      return 'Driver: please choose it from the list, or clear the field.';
    }

    final unreadable = AmountInput.problem(
      'Odometer Value',
      odometerController.text,
    );
    if (unreadable != null) return unreadable;
    if ((AmountInput.parse(odometerController.text) ?? 0) < 0) {
      return "Odometer Value: it can't be below 0.";
    }
    return null;
  }

  /// Saves what the user changed on the open reading. Returns false when the
  /// form needs a correction or Odoo refused it; [saveErrorMessage] says why,
  /// and the form keeps what was typed.
  Future<bool> updateOdometerLog() async {
    if (isSaveLoading || logId == null) return false;
    saveErrorMessage = _formProblem();
    if (saveErrorMessage != null) {
      notifyListeners();
      return false;
    }

    final values = _formValues();
    final changes = Map.of(values)
      ..removeWhere((field, value) => value == _loadedValues[field]);

    /// Odoo may fill in the new vehicle's driver by itself, so the one shown
    /// goes along with a new vehicle.
    if (changes.containsKey('vehicle_id')) {
      changes['driver_id'] = values['driver_id'];
    }
    if (!canChooseDriver) changes.remove('driver_id');

    isSaveLoading = true;
    notifyListeners();
    try {
      if (changes.isNotEmpty) {
        await OdooSessionManager.callKwWithCompany({
          'model': 'fleet.vehicle.odometer',
          'method': 'write',
          'args': [
            [logId],
            changes,
          ],
          'kwargs': {},
        });
      }
      resetData();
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

  /// Creates the reading. Returns false when the form needs a correction or
  /// Odoo refused it; [saveErrorMessage] says why, and the form keeps what was
  /// typed.
  Future<bool> createOdometerLog() async {
    if (isSaveLoading) return false;
    saveErrorMessage = _formProblem();
    if (saveErrorMessage != null) {
      notifyListeners();
      return false;
    }

    final payload = _formValues();
    if (odometerController.text.trim().isEmpty) payload.remove('value');
    if (!canChooseDriver) payload.remove('driver_id');

    isSaveLoading = true;
    notifyListeners();
    try {
      await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle.odometer',
        'method': 'create',
        'args': [payload],
        'kwargs': {},
      });
      resetData();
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

  /// Takes [vehicle] for the reading, together with its current driver, as
  /// Odoo's own form does.
  void selectVehicle(VehicleItem vehicle) {
    selectedVehicle = vehicle;
    selectedVehicleId = vehicle.id;
    _vehicleLabel = vehicle.model.name;
    vehicleController.text = _vehicleLabel;

    selectedDriver = null;
    selectedDriverId = vehicle.driver.id;
    _driverLabel = selectedDriverId == null ? '' : vehicle.driver.name;
    driverController.text = _driverLabel;
    notifyListeners();
  }

  /// Takes [driver] for the reading.
  void selectDriver(drivers.Record driver) {
    selectedDriver = driver;
    selectedDriverId = driver.id;
    _driverLabel = driver.completeName ?? "-";
    driverController.text = _driverLabel;
    notifyListeners();
  }

  /// Empties the form for the next log.
  void resetData() {
    _formToken++;
    _loadedValues = {};
    selectedVehicle = null;
    selectedVehicleId = null;
    _vehicleLabel = '';
    vehicleController.clear();
    selectedDriver = null;
    selectedDriverId = null;
    _driverLabel = '';
    driverController.clear();
    odometerController.clear();
    dateController.clear();
    logId = null;
    isLoadingDetails = false;
    loadDetailsError = false;
    saveErrorMessage = null;
    notifyListeners();
  }

  /// Forgets everything of the account being left, including what its server
  /// supports.
  void clearOnLogout() {
    _isVehicleLoading = false;
    _isDriverLoading = false;
    isSaveLoading = false;
    _logHasOwnDriver = null;
    resetData();
  }

  /// Starts a new log on today's date.
  void setTodayDateIfEmpty() {
    if (dateController.text.isEmpty) setSelectedDate(DateTime.now());
  }

  /// Sets the log date from the date field, as the `yyyy-MM-dd` text Odoo
  /// expects. `null` (a cleared field) empties it.
  void setSelectedDate(DateTime? date) {
    dateController.text = date == null
        ? ''
        : "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
    notifyListeners();
  }

  @override
  void dispose() {
    dateController.dispose();
    vehicleController.dispose();
    driverController.dispose();
    odometerController.dispose();
    super.dispose();
  }
}
