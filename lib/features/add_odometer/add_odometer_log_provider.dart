import 'package:flutter/material.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/widgets/mobo_date_picker.dart';

import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/core/services/fleet_capabilities.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';
import 'package:mobo_projects/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart'
    as Drivers;
import 'package:provider/provider.dart';

class AddOdometerLogProvider extends ChangeNotifier {
  final TextEditingController dateController = TextEditingController();
  final TextEditingController vehicleController = TextEditingController();
  final TextEditingController driverController = TextEditingController();
  final TextEditingController odometerController = TextEditingController();
  final TextEditingController driverEmployeeController =
      TextEditingController();

  double? odometerValue;

  DateTime _selectedDate = DateTime.now();

  VehicleItem? selectedVehicle;
  Drivers.Record? selectedDriver;

  int? selectedVehicleId;
  int? selectedDriverId;
  int? selectedDriverEmployeeId;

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

  bool get canSave {
    return selectedVehicleId != null && dateController.text.isNotEmpty;
  }

  bool validateRequiredFields() {
    return selectedVehicleId != null && dateController.text.isNotEmpty;
  }

  void setOdometerValue(String value) {
    odometerValue = double.tryParse(value);
    notifyListeners();
  }

  AddOdometerLogProvider() {
    vehicleController.addListener(_onVehicleTextChanged);
  }

  void _onVehicleTextChanged() {
    // If user clears the vehicle field manually
    if (vehicleController.text.trim().isEmpty) {
      selectedVehicle = null;
      selectedVehicleId = null;

      //  REMOVE EMPLOYEE DRIVER IMMEDIATELY
      driverEmployeeController.clear();

      notifyListeners();
    }
  }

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

  Future<List<Drivers.Record>> searchDrivers(String query) async {
    _isDriverLoading = true;
    notifyListeners();
    try {
      final result = await Drivers.FetchedFleetDrivers.fetchDrivers(
        query: query.trim(),
      );
      return result.records;
    } finally {
      _isDriverLoading = false;
      notifyListeners();
    }
  }

  /// Loads an existing odometer log into the form so it can be edited.
  /// `vehicle_id`/`driver_id`/`driver_employee_id` come back from `read` as
  /// `[id, display_name]` (or `false` when unset), so this needs no extra
  /// round trip to resolve the picker labels.
  Future<void> fetchOdometerLogDetails(int id) async {
    if (isLoadingDetails) return;
    try {
      isLoadingDetails = true;
      loadDetailsError = false;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final List<dynamic> response = await odooClient({
        'model': 'fleet.vehicle.odometer',
        'method': 'read',
        'args': [
          [id],
        ],
        'kwargs': {
          'fields': [
            'vehicle_id',
            'date',
            'value',
            'driver_id',
            if (hasHrFleet) 'driver_employee_id',
          ],
        },
      });

      if (response.isEmpty) {
        loadDetailsError = true;
        return;
      }

      final record = response.first as Map<String, dynamic>;
      logId = id;

      final vehicle = record['vehicle_id'];
      if (vehicle is List && vehicle.length > 1) {
        selectedVehicleId = vehicle[0] as int;
        vehicleController.text = vehicle[1].toString();
      }

      dateController.text = record['date']?.toString() ?? '';
      odometerController.text = record['value']?.toString() ?? '';
      odometerValue = (record['value'] as num?)?.toDouble();

      final driver = record['driver_id'];
      if (driver is List && driver.length > 1) {
        selectedDriverId = driver[0] as int;
        driverController.text = driver[1].toString();
      }

      final driverEmployee = record['driver_employee_id'];
      if (driverEmployee is List && driverEmployee.length > 1) {
        selectedDriverEmployeeId = driverEmployee[0] as int;
        driverEmployeeController.text = driverEmployee[1].toString();
      }
    } catch (e) {
      loadDetailsError = true;
    } finally {
      isLoadingDetails = false;
      notifyListeners();
    }
  }

  Future<bool> updateOdometerLog() async {
    if (isSaveLoading || logId == null) return false;
    if (!validateRequiredFields()) {
      return false;
    }
    isSaveLoading = true;
    notifyListeners();
    try {
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final payload = {
        "vehicle_id": selectedVehicleId,
        "date": dateController.text,
        "value": odometerValue,
        "driver_id": selectedDriverId,
        if (hasHrFleet) "driver_employee_id": selectedDriverEmployeeId,
      };
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool updated = await odooClient({
        'model': 'fleet.vehicle.odometer',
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
      return false;
    } finally {
      isSaveLoading = false;
      notifyListeners();
    }
  }

  Future<bool> createOdometerLog() async {
    if (isSaveLoading) return false;
    if (!validateRequiredFields()) {
      return false;
    }
    isSaveLoading = true;
    notifyListeners();
    try {
      final bool hasHrFleet = await FleetCapabilities.hasHrFleet();
      final payload = {
        "vehicle_id": selectedVehicleId,
        "date": dateController.text,
        "value": odometerValue,
        "driver_id": selectedDriverId,
        if (hasHrFleet) "driver_employee_id": selectedDriverEmployeeId,
      };
      final odooClient = await OdooSessionManager.callKwWithCompany;
      await odooClient({
        'model': 'fleet.vehicle.odometer',
        'method': 'create',
        'args': [payload],
        'kwargs': {},
      });
      resetData();
      return true;
    } catch (e) {
      return false;
    } finally {
      isSaveLoading = false;
      notifyListeners();
    }
  }

  void selectVehicle(VehicleItem vehicle) {
    selectedVehicle = vehicle;
    selectedVehicleId = vehicle.id;

    vehicleController.text = vehicle.model.name;

    /// The log's driver follows the vehicle's current driver (`driver_id`, a
    /// partner) — as Odoo's own form does. Only the employee driver used to
    /// be copied, so the Driver field stayed empty. A vehicle with no driver
    /// clears it instead of keeping the previous vehicle's driver.
    final driverId = vehicle.driver.id;
    if (driverId != null) {
      selectedDriver = null;
      selectedDriverId = driverId;
      driverController.text = vehicle.driver.name;
    } else {
      selectedDriver = null;
      selectedDriverId = null;
      driverController.clear();
    }

    if (vehicle.driverEmployee.id != null) {
      driverEmployeeController.text = vehicle.driverEmployee.name;
      selectedDriverEmployeeId = vehicle.driverEmployee.id;
    } else {
      driverEmployeeController.text = "";
      selectedDriverEmployeeId = null;
    }

    notifyListeners();
  }

  void selectDriver(Drivers.Record driver) {
    selectedDriver = driver;
    selectedDriverId = driver.id;
    driverController.text = driver.completeName ?? "";
    notifyListeners();
  }

  void resetData() {
    clearVehicle();
    clearDriver();

    odometerController.clear();
    dateController.clear();

    odometerValue = null;
    _selectedDate = DateTime.now();
    logId = null;
    loadDetailsError = false;

    notifyListeners();
  }

  void clearOnLogout() {
    dateController.clear();
    vehicleController.clear();
    driverController.clear();
    odometerController.clear();
    driverEmployeeController.clear();
    selectedVehicle = null;
    selectedVehicleId = null;
    selectedDriver = null;
    selectedDriverId = null;
    selectedDriverEmployeeId = null;
    odometerValue = null;
    _selectedDate = DateTime.now();
    _isVehicleLoading = false;
    _isDriverLoading = false;
    isSaveLoading = false;
    logId = null;
    isLoadingDetails = false;
    loadDetailsError = false;

    notifyListeners();
  }

  void clearVehicle() {
    selectedVehicle = null;
    selectedVehicleId = null;
    vehicleController.clear();
    driverEmployeeController.clear();
    notifyListeners();
  }

  void clearDriver() {
    selectedDriver = null;
    selectedDriverId = null;
    driverController.clear();
    notifyListeners();
  }

  bool validateVehicle(BuildContext context) {
    if (selectedVehicleId == null) {
      CustomSnackbar.showError(context, 'Please select a valid vehicle');
      return false;
    }
    return true;
  }

  void setTodayDateIfEmpty() {
    if (dateController.text.isEmpty) {
      final today = DateTime.now();
      _selectedDate = today;
      dateController.text =
          "${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}";
      notifyListeners();
    }
  }

  /// Sets the log date from [MoboDateField]'s `onChanged`, writing
  /// `dateController.text` in the exact same `yyyy-MM-dd` format
  /// [chooseDate]/[setTodayDateIfEmpty] always have — this is what
  /// `createOdometerLog`/`updateOdometerLog` send straight to Odoo as the
  /// `date` field. `null` (a cleared field) empties the controller.
  void setSelectedDate(DateTime? date) {
    if (date == null) {
      dateController.clear();
    } else {
      _selectedDate = date;
      dateController.text =
          "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
    }
    notifyListeners();
  }

  Future<void> chooseDate(BuildContext context) async {
    final DateTime today = DateTime.now();

    final DateTime? pickedDate = await MoboDatePicker.show(
      context: context,
      initialDate: _selectedDate.isBefore(today) ? today : _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (pickedDate != null) {
      _selectedDate = pickedDate;
      dateController.text =
          "${pickedDate.year}-${pickedDate.month.toString().padLeft(2, '0')}-${pickedDate.day.toString().padLeft(2, '0')}";
      notifyListeners();
    }
  }

  @override
  void dispose() {
    vehicleController.removeListener(_onVehicleTextChanged);
    dateController.dispose();
    vehicleController.dispose();
    driverController.dispose();
    odometerController.dispose();
    driverEmployeeController.dispose();
    super.dispose();
  }
}
