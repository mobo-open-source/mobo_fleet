import 'package:mobo_projects/core/utils/app_date.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobo_projects/core/designs/widget_snackbar.dart';
import 'package:mobo_projects/core/widgets/mobo_date_picker.dart';
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';

import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart';

import 'package:mobo_projects/models/model_vehicles_list.dart' as vehiclesList;
import 'package:mobo_projects/models/model_fetch_fleet_manager.dart';
import 'package:mobo_projects/models/model_fetch_vehicle_category.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_state.dart';
import 'package:mobo_projects/models/model_fetched_fleet_fuel_type_selections.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_details.dart';
import 'package:intl/intl.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_tags.dart';
import 'package:mobo_projects/core/services/odoo_field_support.dart';
import 'package:mobo_projects/core/utils/remote_search.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:odoo_rpc/odoo_rpc.dart';

class VehiclesDetailsProvider extends ChangeNotifier {
  /// Spellings of the vehicle's "first contract date", newest series first.
  ///
  /// `first_contract_date` is the name in Odoo 17 and 18; `contract_date_start`
  /// is the rename this app anticipates in a later series. Which one the
  /// database actually has is resolved through [OdooFieldSupport] rather than
  /// from `serverVersion`, so neither spelling has to be tied to a version
  /// cutoff — and a server with neither simply drops the field instead of
  /// failing the call.
  static const List<String> _contractDateFieldCandidates = [
    'contract_date_start',
    'first_contract_date',
  ];

  /// Whether this database has `fleet.vehicle.vehicle_range` (Odoo 18+).
  ///
  /// Drives the visibility of the Range field: without it the input would sit
  /// there permanently blank and quietly drop whatever the user typed, since
  /// the save now prunes unsupported keys rather than failing on them.
  /// Defaults to `true` so the field is present until a read says otherwise —
  /// the same optimistic stance [OdooFieldSupport] takes on a failed probe.
  bool supportsVehicleRange = true;

  /// Whether this database has `fleet.vehicle.horsepower_tax` (removed in
  /// Odoo 20). Hidden when absent: the save prunes unsupported keys, so an
  /// editable input would accept a value and silently drop it. Resolved from
  /// the server's own field list like [supportsVehicleRange], and optimistic
  /// (`true`) until a probe says otherwise.
  bool supportsHorsepowerTax = true;

  /// Resolves optional-field support without needing a vehicle record, so the
  /// create form (which never runs `fetchVehicleDetails`) hides them too.
  Future<void> resolveFieldSupport() async {
    final available = await OdooFieldSupport.fieldsOf('fleet.vehicle');
    if (available.isEmpty) return;
    final range = available.contains('vehicle_range');
    final tax = available.contains('horsepower_tax');
    if (range == supportsVehicleRange && tax == supportsHorsepowerTax) return;
    supportsVehicleRange = range;
    supportsHorsepowerTax = tax;
    notifyListeners();
  }

  int selectedVehicleDetailsIndex = 0;
  int? vehicleId;
  int? driverId;
  int? futureDriverId;
  int? fleetManagerId;

  String? selectedFuelTypeKey;
  String? selectedTransmissionTypeKey;
  String? selectedBikeFrameTypeKey;

  ModelFleetVehicleDetails? modelFleetVehicleDetails;
  ModelFleetVehicleTags? modelFleetVehicleTags;
  List<vehiclesList.VehicleModelItem> _vehicleList = const [];
  vehiclesList.VehicleModelItem? selectedVehicle;
  ModelFetchVehicleCategory? modelVehicleCategory;
  VehicleCategoryItem? vehicleCategoryItem;
  ModelFleetVehicleState? modelVehicleState;
  ModelSeparateDriverList? modelSeparateDriverList;
  Record? selectedDriver;
  Record? selectedFutureDriver;
  ModelFetchFleetManager? modelFetchFleetManager;
  UserRecord? selectedFleetManager;

  DateTime initialDate = DateTime.now();

  /// showDropsDowns
  bool showYearDropdown = false;
  bool showTransmissionDropDown = false;
  bool showFuelTypeDropdown = false;
  bool showBikeFrameTypeDropdown = false;

  /// Searches
  String _search = "";
  String _tagsSearch = "";
  Timer? _tagsSearchDebounce;
  int _tagsRequestId = 0;
  final RemoteSearch _vehicleRemote = RemoteSearch();
  final RemoteSearch _categoryRemote = RemoteSearch();
  final RemoteSearch _driverRemote = RemoteSearch();
  final RemoteSearch _futureDriverRemote = RemoteSearch();
  final RemoteSearch _fleetManagerRemote = RemoteSearch();
  String _vehicleCategorySearch = "";
  String _driverSearch = "";
  String _futureDriverSearch = "";
  String _fleetManagerSearch = "";

  TextEditingController vehicleController = TextEditingController();
  TextEditingController categoryController = TextEditingController();
  final TextEditingController fleetManagerController = TextEditingController();
  TextEditingController futureDriverController = TextEditingController();
  TextEditingController driverController = TextEditingController();
  TextEditingController licensePlateController = TextEditingController();
  TextEditingController chassisNumberController = TextEditingController();
  TextEditingController lastOdometerController = TextEditingController();
  TextEditingController locationController = TextEditingController();
  TextEditingController tagsController = TextEditingController();
  TextEditingController assignedDateController = TextEditingController();
  TextEditingController orderDateController = TextEditingController();
  TextEditingController registrationDateController = TextEditingController();
  TextEditingController cancellationDateController = TextEditingController();
  TextEditingController horsePowerTaxationController = TextEditingController();
  TextEditingController firstContractDateController = TextEditingController();
  TextEditingController catalogValueController = TextEditingController();
  TextEditingController purchaseValueController = TextEditingController();
  TextEditingController residualValueController = TextEditingController();
  TextEditingController modelYearController = TextEditingController();
  TextEditingController modelSeatingCapacityController =
      TextEditingController();
  TextEditingController modelNoOfDoorsController = TextEditingController();
  TextEditingController modelColorController = TextEditingController();
  TextEditingController engineFuelTypeController = TextEditingController();
  TextEditingController engineTransmissionController = TextEditingController();
  TextEditingController enginePowerController = TextEditingController();
  TextEditingController engineRangeController = TextEditingController();
  TextEditingController engineC02EmissionController = TextEditingController();
  TextEditingController engineEmissionStandardController =
      TextEditingController();
  TextEditingController vehicleDetailsNotes = TextEditingController();

  /// Bike specific
  TextEditingController bikeFrameTypeController = TextEditingController();
  TextEditingController bikeFrameSizeController = TextEditingController();

  List<BikeFrameTypeItem> bikeFrameTypes = [];
  List<BikeFrameTypeItem> filteredBikeFrameTypes = [];
  List<TagItem> vehicleTags = [];
  List<FleetTagItem> selectedTags = [];
  List<int> filteredYears = [];
  List<FuelTypeSelectionItem> fuelTypes = [];
  List<FuelTypeSelectionItem> filteredFuelTypes = [];
  List<TransmissionTypeSelectionItem> transmissionTypes = [];
  List<TransmissionTypeSelectionItem> filteredTransmissionTypes = [];

  /// Details Loading
  bool isVehicleDetailsLoading = false;
  bool isVehicleLoading = false;
  bool isTagsLoading = false;
  bool isDriverLoading = false;
  bool isFutureDriverLoading = false;
  bool isFleetManagerLoading = false;
  bool isFuelTypeLoading = false;
  bool isTransmissionTypeLoading = false;
  bool isBikeFrameTypeLoading = false;
  bool isVehicleCategoryLoading = false;
  bool isVehicleStateLoading = false;
  bool isVehicleStateUpdating = false;

  bool vehicleError = false;
  bool tagsError = false;
  bool driverError = false;
  bool futureDriverError = false;
  bool fleetManagerError = false;
  bool vehicleCategoryError = false;
  bool bikeFrameTypeError = false;
  bool fuelTypeError = false;
  bool transmissionTypeError = false;
  bool vehicleStateError = false;

  /// List showing
  bool showVehicleList = false;
  bool showTagsList = false;
  bool showDriverList = false;
  bool showFutureDriverList = false;
  bool showFleetManagerList = false;
  bool showVehicleCategoryList = false;

  bool isTaxInfoEdit = false;
  bool isModelInfoEdit = false;
  bool isNotesInfoEdit = false;

  /// Updating
  bool isVehiclesDetailsUpdating = false;

  /// Vehicle type (Car / Bike)
  String? selectedVehicleType;
  bool get isCar => selectedVehicleType == 'car';
  bool get isBike => selectedVehicleType == 'bike';

  bool _planToChangeCar = false;
  bool _planToChangeBike = false;
  bool get planToChangeCar => _planToChangeCar;
  bool get planToChangeBike => _planToChangeBike;

  void setPlanToChangeCar(bool? value) {
    _planToChangeCar = value ?? false;
    notifyListeners();
  }

  void setPlanToChangeBike(bool? value) {
    _planToChangeBike = value ?? false;
    notifyListeners();
  }

  /// Selected Vehicle Bike Features
  bool _hasElectricAssistance = false;
  bool get hasElectricAssistance => _hasElectricAssistance;

  void toggleElectricAssistance(bool? value) {
    _hasElectricAssistance = value ?? false;
    notifyListeners();
  }

  void editClearFunction() {
    isTaxInfoEdit = false;
    isModelInfoEdit = false;
    isNotesInfoEdit = false;
  }

  Future<void> loadBikeFrameTypes() async {
    if (isBikeFrameTypeLoading || bikeFrameTypes.isNotEmpty) return;

    try {
      isBikeFrameTypeLoading = true;
      bikeFrameTypeError = false;
      notifyListeners();

      final rawList = await FetchFleetManager.fetchBikeFrameTypesRaw();

      bikeFrameTypes = rawList
          .map((e) => BikeFrameTypeItem.fromRaw(e))
          .toList();

      filteredBikeFrameTypes = bikeFrameTypes;
    } catch (e) {
      bikeFrameTypeError = true;
    } finally {
      isBikeFrameTypeLoading = false;
      notifyListeners();
    }
  }

  void toggleBikeFrameTypeDropdown() async {
    final opening = !showBikeFrameTypeDropdown;
    showBikeFrameTypeDropdown = !showBikeFrameTypeDropdown;
    notifyListeners();

    if (opening && bikeFrameTypes.isEmpty) {
      await loadBikeFrameTypes();
    }
  }

  void filterBikeFrameTypes(String value) {
    filteredBikeFrameTypes = bikeFrameTypes
        .where((e) => e.label.toLowerCase().contains(value.toLowerCase()))
        .toList();
    notifyListeners();
  }

  void selectBikeFrameType(BikeFrameTypeItem item) {
    bikeFrameTypeController.text = item.label;
    selectedBikeFrameTypeKey = item.key;
    showBikeFrameTypeDropdown = false;
    notifyListeners();
  }

  /// Selected Vehicle Car Features

  bool _isCarAvailable = false;
  bool get isCarAvailable => _isCarAvailable;

  void setVehicleAvailable(bool? value) {
    _isCarAvailable = value ?? true;
    notifyListeners();
  }

  void vehicleAvailabilityToggle(bool? value) {
    if (value == null) return;
    _isCarAvailable = value;
    notifyListeners();
  }

  void editIconFalse() {
    isTaxInfoEdit = false;
    isModelInfoEdit = false;
    isNotesInfoEdit = false;
  }

  String stripHtmlTags(String html) {
    final RegExp exp = RegExp(
      r'<[^>]*>',
      multiLine: true,
      caseSensitive: false,
    );
    return html.replaceAll(exp, '').trim();
  }

  void initializeAddVehicle() {
    isTaxInfoEdit = false;
    isModelInfoEdit = false;
    isNotesInfoEdit = false;
    clearAllControllers();
    selectedTags.clear();
    tagsController.clear();
    _tagsSearch = "";
    showTagsList = false;
    selectedVehicle = null;
    selectedDriver = null;
    selectedFutureDriver = null;
    selectedFleetManager = null;
    selectedFuelTypeKey = null;
    selectedVehicleType = null;
    selectedTransmissionTypeKey = null;
    selectedBikeFrameTypeKey = null;
    vehicleCategoryItem = null;
    _hasElectricAssistance = false;
    _isChecked = false;
    _isCarAvailable = true;
    _planToChangeCar = false;
    _planToChangeBike = false;
    notifyListeners();
  }

  bool validateVehicleModel() {
    if (vehicleController.text.trim().isEmpty) {
      return false;
    }
    if (vehicleId == null && selectedVehicle == null) {
      return false;
    }
    return true;
  }

  void clearAllControllers() {
    categoryController.clear();
    vehicleController.clear();
    fleetManagerController.clear();
    futureDriverController.clear();
    driverController.clear();
    licensePlateController.clear();
    chassisNumberController.clear();
    lastOdometerController.clear();
    locationController.clear();
    tagsController.clear();
    assignedDateController.clear();
    orderDateController.clear();
    registrationDateController.clear();
    cancellationDateController.clear();
    horsePowerTaxationController.clear();
    firstContractDateController.clear();
    catalogValueController.clear();
    purchaseValueController.clear();
    residualValueController.clear();
    modelYearController.clear();
    modelSeatingCapacityController.clear();
    modelNoOfDoorsController.clear();
    modelColorController.clear();
    engineFuelTypeController.clear();
    engineTransmissionController.clear();
    enginePowerController.clear();
    engineRangeController.clear();
    engineC02EmissionController.clear();
    bikeFrameTypeController.clear();
    bikeFrameSizeController.clear();
    _hasElectricAssistance = false;
    engineEmissionStandardController.clear();
    vehicleDetailsNotes.clear();
  }

  bool _isChecked = false;
  bool get isChecked => _isChecked;

  void setModelDataInto(bool? trailerHook) {
    _isChecked = trailerHook ?? false;
    notifyListeners();
  }

  void trailerHitchedToggle(bool? value) {
    if (value == null) return;
    _isChecked = value;
    notifyListeners();
  }

  /// Vehicles Fetching for Dropdown

  /// Results come straight from the server search (see [fetchVehiclesList]).
  List<vehiclesList.VehicleModelItem> get filteredVehicles => _vehicleList;

  void validateTypedVehicle(BuildContext context) {
    final typedText = vehicleController.text.trim().toLowerCase();

    if (typedText.isEmpty) return;

    final exists = _vehicleList.any((v) => v.name.toLowerCase() == typedText);

    if (!exists) {
      selectedVehicle = null;

      final rootContext = Navigator.of(context, rootNavigator: true).context;
      CustomSnackbar.showError(rootContext, "Selected vehicle is not present");
    }
  }

  void selectVehicle(vehiclesList.VehicleModelItem vehicle) {
    selectedVehicle = vehicle;
    vehicleController.text = vehicle.name;
    _search = "";
    showVehicleList = false;

    /// The model decides whether the car or the bike sections (and the
    /// matching "plan to change" flag) apply — on a create form nothing else
    /// sets it, so the Model tab stayed empty after picking a model.
    final type = normalizeVehicleType(vehicle.vehicleType);
    if (type.isNotEmpty && type != selectedVehicleType) {
      selectedVehicleType = type;
      if (type == 'bike') loadBikeFrameTypes();
    }
    notifyListeners();
  }

  Future<void> toggleVehicleList(BuildContext context) async {
    final opening = !showVehicleList;
    showVehicleList = !showVehicleList;
    _vehicleRemote.cancelPending();
    _search = "";
    notifyListeners();

    if (opening) await fetchVehiclesList();
  }

  void updateVehicleSearch(String value) {
    _search = value;

    /// Emptying the text (e.g. backspacing a chosen value away) means
    /// nothing is chosen any more — drop the selection so the list stops
    /// marking it and the form doesn't keep submitting it.
    if (value.trim().isEmpty && selectedVehicle != null) {
      selectedVehicle = null;
      notifyListeners();
    }
    _vehicleRemote.schedule(() => fetchVehiclesList(query: _search));
  }

  Future<void> fetchVehiclesList({String query = ""}) async {
    final token = _vehicleRemote.begin();
    try {
      isVehicleLoading = true;
      vehicleError = false;
      notifyListeners();
      final result = await FetchFleetManager.fetchVehicleModels(query: query);
      if (!_vehicleRemote.isLatest(token)) return;
      _vehicleList = result;
    } catch (e) {
      if (!_vehicleRemote.isLatest(token)) return;
      vehicleError = true;
    } finally {
      if (_vehicleRemote.isLatest(token)) {
        isVehicleLoading = false;
        notifyListeners();
      }
    }
  }

  /// Vehicles Category for Dropdown

  List<VehicleCategoryItem> get filteredCategory => vehicleCategories;

  void selectVehicleCategory(VehicleCategoryItem category) {
    vehicleCategoryItem = category;
    categoryController.text = category.name;

    _vehicleCategorySearch = "";
    showVehicleCategoryList = false;
    vehicleCategoryError = false;

    notifyListeners();
  }

  bool isCreatingVehicleCategory = false;

  /// Creates a new `fleet.vehicle.model.category` and immediately selects
  /// it — this picker was search-only until now.
  Future<bool> createAndSelectVehicleCategory(String name) async {
    if (isCreatingVehicleCategory) return false;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;

    isCreatingVehicleCategory = true;
    notifyListeners();
    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final dynamic created = await odooClient({
        'model': 'fleet.vehicle.model.category',
        'method': 'create',
        'args': [
          {'name': trimmed},
        ],
        'kwargs': {},
      });
      final int newId = created is List ? created.first as int : created as int;

      final newCategory = VehicleCategoryItem(
        id: newId,
        sequence: 0,
        name: trimmed,
      );

      vehicleCategories.add(newCategory);
      modelVehicleCategory = ModelFetchVehicleCategory(
        length: vehicleCategories.length,
        records: vehicleCategories,
      );
      selectVehicleCategory(newCategory);
      return true;
    } catch (e) {
      return false;
    } finally {
      isCreatingVehicleCategory = false;
      notifyListeners();
    }
  }

  Future<void> toggleVehicleCategoryList() async {
    final opening = !showVehicleCategoryList;
    showVehicleCategoryList = !showVehicleCategoryList;
    _categoryRemote.cancelPending();
    _vehicleCategorySearch = "";
    notifyListeners();

    if (opening) await fetchVehicleCategories();
  }

  void updateVehicleCategorySearch(String value) {
    _vehicleCategorySearch = value;
    if (value.trim().isEmpty && vehicleCategoryItem != null) {
      vehicleCategoryItem = null;
      notifyListeners();
    }
    _categoryRemote.schedule(
      () => fetchVehicleCategories(query: _vehicleCategorySearch),
    );
  }

  List<VehicleCategoryItem> vehicleCategories = [];

  Future<void> fetchVehicleCategories({String query = ''}) async {
    final token = _categoryRemote.begin();

    try {
      isVehicleCategoryLoading = true;
      vehicleCategoryError = false;
      notifyListeners();
      final result = await FetchFleetManager.fetchVehicleCategories(
        query: query,
      );
      if (!_categoryRemote.isLatest(token)) return;
      modelVehicleCategory = result;
      vehicleCategories = result.records;
    } catch (e) {
      if (!_categoryRemote.isLatest(token)) return;
      vehicleCategoryError = true;
    } finally {
      if (_categoryRemote.isLatest(token)) {
        isVehicleCategoryLoading = false;
        notifyListeners();
      }
    }
  }

  /// Fleet Kanban stage list (New Request, Registered, To Renew, …).
  Future<void> fetchVehicleStates() async {
    if (isVehicleStateLoading) return;

    try {
      isVehicleStateLoading = true;
      vehicleStateError = false;
      notifyListeners();
      modelVehicleState = await FetchFleetManager.fetchVehicleStates();
    } catch (e) {
      vehicleStateError = true;
    } finally {
      isVehicleStateLoading = false;
      notifyListeners();
    }
  }

  /// Moves [vehicleId] to a different fleet stage (the mobile equivalent of
  /// dragging a card between Kanban columns in Odoo), then reloads the
  /// vehicle so its badge reflects the new stage immediately.
  Future<bool> updateVehicleState({
    required int vehicleId,
    required VehicleStateItem newState,
  }) async {
    if (isVehicleStateUpdating) return false;

    try {
      isVehicleStateUpdating = true;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;
      final bool updated = await odooClient({
        'model': 'fleet.vehicle',
        'method': 'write',
        'args': [
          [vehicleId],
          {'state_id': newState.id},
        ],
        'kwargs': {},
      });

      if (!updated) return false;

      await fetchVehicleDetails(vehicleId);
      return true;
    } catch (e) {
      return false;
    } finally {
      isVehicleStateUpdating = false;
      notifyListeners();
    }
  }

  /// Tags fetching for Dropdown

  Future<void> fetchVehiclesTags({String query = ''}) async {
    /// Latest request wins: a slow response for an older keystroke must not
    /// overwrite the results of a newer one.
    final requestId = ++_tagsRequestId;

    try {
      isTagsLoading = true;
      tagsError = false;
      notifyListeners();

      final result = await FetchFleetManager.fetchTags(
        query: query,
      ).timeout(const Duration(seconds: 20));
      if (requestId != _tagsRequestId) return;
      modelFleetVehicleTags = result;
    } catch (e) {
      if (requestId != _tagsRequestId) return;
      tagsError = true;
    } finally {
      if (requestId == _tagsRequestId) {
        isTagsLoading = false;
        notifyListeners();
      }
    }
  }

  /// Results come straight from the server search, no client-side filtering.
  List<FleetTagItem> get filteredTags =>
      modelFleetVehicleTags?.records ?? const [];

  Future<void> toggleTagsList() async {
    final opening = !showTagsList;
    showTagsList = !showTagsList;
    _tagsSearchDebounce?.cancel();
    _tagsSearch = "";

    if (!opening) {
      /// Closing abandons any in-flight request, so a late response (or its
      /// loading flag) can't leak into the next time the panel opens.
      _tagsRequestId++;
      isTagsLoading = false;
    }
    notifyListeners();

    /// Reload from Odoo on every open so a previous search's results — or
    /// tags created since — are always reflected.
    if (opening) await fetchVehiclesTags();
  }

  void updateTagsSearch(String value) {
    _tagsSearch = value;
    if (!showTagsList) return;
    _tagsSearchDebounce?.cancel();
    _tagsSearchDebounce = Timer(
      const Duration(milliseconds: 400),
      () => fetchVehiclesTags(query: _tagsSearch),
    );
  }

  void toggleTagSelection(FleetTagItem tag) {
    final exists = selectedTags.any((t) => t.id == tag.id);

    if (exists) {
      selectedTags.removeWhere((t) => t.id == tag.id);
    } else {
      selectedTags.add(tag);
    }

    tagsController.text = selectedTags.map((e) => e.name).join(", ");

    tagsError = false;
    notifyListeners();
  }

  bool isCreatingTag = false;

  /// Creates a new `fleet.vehicle.tag` and immediately selects it — the
  /// tags picker was search-only until now, so a tag missing from Odoo
  /// meant leaving the form to add it in the backend first.
  Future<bool> createAndSelectTag(String name, int color) async {
    if (isCreatingTag) return false;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;

    isCreatingTag = true;
    notifyListeners();
    try {
      final odooClient = await OdooSessionManager.callKwWithCompany;
      final dynamic created = await odooClient({
        'model': 'fleet.vehicle.tag',
        'method': 'create',
        'args': [
          {'name': trimmed, 'color': color},
        ],
        'kwargs': {},
      });
      final int newId = created is List ? created.first as int : created as int;

      final newTag = FleetTagItem(id: newId, name: trimmed, color: color);

      modelFleetVehicleTags ??= ModelFleetVehicleTags(length: 0, records: []);
      modelFleetVehicleTags!.records.add(newTag);
      selectedTags.add(newTag);
      tagsController.text = selectedTags.map((e) => e.name).join(", ");
      tagsError = false;
      return true;
    } catch (e) {
      return false;
    } finally {
      isCreatingTag = false;
      notifyListeners();
    }
  }

  List<Record> get filteredDrivers => _driverResults;

  void selectDriver(Record driver) {
    selectedDriver = driver;
    driverId = driver.id;
    driverController.text = driver.completeName ?? "";
    _driverSearch = "";
    showDriverList = false;
    driverError = false;
    notifyListeners();
  }

  Future<void> toggleDriverList() async {
    final opening = !showDriverList;
    showDriverList = !showDriverList;
    _driverRemote.cancelPending();
    _driverSearch = "";
    notifyListeners();

    if (opening) await fetchDriversList();
  }

  void updateDriverSearch(String value) {
    _driverSearch = value;
    if (value.trim().isEmpty && (selectedDriver != null || driverId != null)) {
      selectedDriver = null;
      driverId = null;
      notifyListeners();
    }
    _driverRemote.schedule(() => fetchDriversList(query: _driverSearch));
  }

  /// Each driver picker keeps its own result list — they used to share one,
  /// so searching in one overwrote the other's options.
  List<Record> _driverResults = [];
  List<Record> _futureDriverResults = [];

  Future<void> fetchDriversList({String query = ''}) async {
    final token = _driverRemote.begin();

    try {
      isDriverLoading = true;
      driverError = false;
      notifyListeners();

      final result = await FetchedFleetDrivers.fetchDrivers(query: query);
      if (!_driverRemote.isLatest(token)) return;
      modelSeparateDriverList = result;
      _driverResults = result.records;
    } catch (e) {
      if (!_driverRemote.isLatest(token)) return;
      driverError = true;
    } finally {
      if (_driverRemote.isLatest(token)) {
        isDriverLoading = false;
        notifyListeners();
      }
    }
  }

  /// Future Driving Fetching

  List<Record> get filteredFutureDrivers => _futureDriverResults;

  void selectFutureDriver(Record futureDriver) {
    selectedFutureDriver = futureDriver;
    futureDriverId = futureDriver.id;
    futureDriverController.text = futureDriver.completeName ?? "";
    _futureDriverSearch = "";
    showFutureDriverList = false;
    futureDriverError = false;
    notifyListeners();
  }

  Future<void> toggleFutureDriverList() async {
    final opening = !showFutureDriverList;
    showFutureDriverList = !showFutureDriverList;
    _futureDriverRemote.cancelPending();
    _futureDriverSearch = "";
    notifyListeners();

    if (opening) await fetchFutureDriversList();
  }

  void updateFutureDriverSearch(String value) {
    _futureDriverSearch = value;
    if (value.trim().isEmpty &&
        (selectedFutureDriver != null || futureDriverId != null)) {
      selectedFutureDriver = null;
      futureDriverId = null;
      notifyListeners();
    }
    _futureDriverRemote.schedule(
      () => fetchFutureDriversList(query: _futureDriverSearch),
    );
  }

  Future<void> fetchFutureDriversList({String query = ''}) async {
    final token = _futureDriverRemote.begin();

    try {
      isFutureDriverLoading = true;
      futureDriverError = false;
      notifyListeners();

      final result = await FetchedFleetDrivers.fetchDrivers(query: query);
      if (!_futureDriverRemote.isLatest(token)) return;
      modelSeparateDriverList = result;
      _futureDriverResults = result.records;
    } catch (e) {
      if (!_futureDriverRemote.isLatest(token)) return;
      futureDriverError = true;
    } finally {
      if (_futureDriverRemote.isLatest(token)) {
        isFutureDriverLoading = false;
        notifyListeners();
      }
    }
  }

  /// Fleet Manager Fetching

  List<UserRecord> get filteredFleetManagers =>
      modelFetchFleetManager?.records ?? const [];

  void selectFleetManager(UserRecord fleetManager) {
    selectedFleetManager = fleetManager;
    fleetManagerId = fleetManager.id;

    fleetManagerController.text = fleetManager.name;

    _fleetManagerSearch = "";
    showFleetManagerList = false;
    fleetManagerError = false;

    notifyListeners();
  }

  Future<void> toggleFleetManagerList() async {
    final opening = !showFleetManagerList;
    showFleetManagerList = !showFleetManagerList;
    _fleetManagerRemote.cancelPending();
    _fleetManagerSearch = "";
    notifyListeners();

    if (opening) await fetchFleetManager();
  }

  void updateFleetManagerSearch(String value) {
    if (!showFleetManagerList) return;
    _fleetManagerSearch = value;
    if (value.trim().isEmpty &&
        (selectedFleetManager != null || fleetManagerId != null)) {
      selectedFleetManager = null;
      fleetManagerId = null;
      notifyListeners();
    }
    _fleetManagerRemote.schedule(
      () => fetchFleetManager(query: _fleetManagerSearch),
    );
  }

  Future<void> fetchFleetManager({String query = ''}) async {
    final token = _fleetManagerRemote.begin();

    try {
      isFleetManagerLoading = true;
      fleetManagerError = false;
      notifyListeners();

      final result = await FetchFleetManager.fetchUsers(query: query);
      if (!_fleetManagerRemote.isLatest(token)) return;
      modelFetchFleetManager = result;
    } catch (e) {
      if (!_fleetManagerRemote.isLatest(token)) return;
      fleetManagerError = true;
    } finally {
      if (_fleetManagerRemote.isLatest(token)) {
        isFleetManagerLoading = false;
        notifyListeners();
      }
    }
  }

  void _assignedVehicleToController(VehicleItem v) {
    assignedDateController.text = formattedDate(
      v.nextAssignationDate.toString(),
    );
    orderDateController.text = formattedDate(v.orderDate.toString());
    registrationDateController.text = formattedDate(
      v.acquisitionDate.toString(),
    );
    if (v.driver != null) {
      driverId = v.driver!.id;
      driverController.text = v.driver?.name ?? "";
    }
    if (v.futureDriver != null) {
      futureDriverId = v.futureDriver?.id;
      futureDriverController.text = v.futureDriver?.name ?? "";
    }
    if (v.manager != null) {
      fleetManagerId = v.manager?.id;
      fleetManagerController.text = v.manager?.name ?? "";
    }

    cancellationDateController.text = formattedDate(v.writeOffDate.toString());
    locationController.text = v?.location.toString() ?? "";
    chassisNumberController.text = v?.vinSn.toString() ?? "";
    vehicleController.text = v?.model?.name.toString() ?? "";
    categoryController.text = v?.category?.name.toString() ?? "";
    lastOdometerController.text = v?.odometer.toString() ?? "";
    _loadedOdometer = v?.odometer.toString() ?? "";
    licensePlateController.text = v?.licensePlate?.toString() ?? "";
    horsePowerTaxationController.text = v?.horsepowerTax?.toString() ?? "";
    firstContractDateController.text = formatDate(
      v.contractDateStart.toString(),
    );
    catalogValueController.text = v?.carValue.toString() ?? "";
    purchaseValueController.text = v?.netCarValue.toString() ?? "";
    residualValueController.text = v?.residualValue.toString() ?? "";
    setModelDataInto(v.trailerHook);
    if (selectedVehicleType == 'car') {
      _planToChangeCar = v.planToChangeCar;
    } else if (selectedVehicleType == 'bike') {
      _planToChangeBike = v.planToChangeBike;

      final frameKey = v.frameType.trim().toLowerCase();

      final matches = bikeFrameTypes
          .where((e) => e.key.toLowerCase() == frameKey)
          .toList();

      if (matches.isNotEmpty) {
        final matched = matches.first;
        selectedBikeFrameTypeKey = matched.key;
        bikeFrameTypeController.text = matched.label;
      } else {
        selectedBikeFrameTypeKey = null;
        bikeFrameTypeController.clear();
      }

      if (v.frameSize != null && v.frameSize > 0) {
        bikeFrameSizeController.text = v.frameSize.toStringAsFixed(0);
      } else {
        bikeFrameSizeController.clear();
      }

      _hasElectricAssistance = v.electricAssistance ?? false;
    }

    if (v.modelYear.isNotEmpty && v.modelYear != "false") {
      modelYearController.text = v.modelYear;
    } else {
      modelYearController.clear();
    }
    modelSeatingCapacityController.text = v?.seats.toString() ?? "";
    modelNoOfDoorsController.text = v?.doors.toString() ?? "";
    modelColorController.text = v?.color.toString() ?? "";
    engineFuelTypeController.text = v?.fuelType.toString() ?? "";
    engineTransmissionController.text = v?.transmission.toString() ?? "";

    /// Remember the stored keys, not just the text. The save sends
    /// `fuel_type`/`transmission` from these, and they used to be set only by
    /// picking from the dropdown — so saving any other tab's edit wrote
    /// `false` over both, wiping them on the vehicle.
    final fuelKey = v?.fuelType.toString().trim() ?? "";
    selectedFuelTypeKey = (fuelKey.isEmpty || fuelKey == "false")
        ? null
        : fuelKey;
    final transmissionKey = v?.transmission.toString().trim() ?? "";
    selectedTransmissionTypeKey =
        (transmissionKey.isEmpty || transmissionKey == "false")
        ? null
        : transmissionKey;
    for (final item in fuelTypes) {
      if (item.key == selectedFuelTypeKey) {
        engineFuelTypeController.text = item.label;
      }
    }
    for (final item in transmissionTypes) {
      if (item.key == selectedTransmissionTypeKey) {
        engineTransmissionController.text = item.label;
      }
    }
    enginePowerController.text = v?.power.toString() ?? "";
    engineRangeController.text = v?.vehicleRange.toString() ?? "";
    engineC02EmissionController.text = v?.co2.toString() ?? "";
    engineEmissionStandardController.text = v?.co2Standard.toString() ?? "";
    vehicleDetailsNotes.text = v?.description.toString() ?? "";
  }

  /// Tapping the pencil while already editing is a cancel: put every field
  /// back to what was loaded from Odoo instead of leaving the unsaved edits
  /// sitting in the (now read-only) fields.
  void toggleTaxInfoEditMode() {
    if (isTaxInfoEdit) reassignFromModel();
    isTaxInfoEdit = !isTaxInfoEdit;
    closeAllDropdowns();
    notifyListeners();
  }

  void toggleModelInfoEdit() {
    if (isModelInfoEdit) reassignFromModel();
    isModelInfoEdit = !isModelInfoEdit;
    closeAllDropdowns();
    notifyListeners();
  }

  void toggleNotesInfoEdit() {
    if (isNotesInfoEdit) reassignFromModel();
    isNotesInfoEdit = !isNotesInfoEdit;
    notifyListeners();
  }

  String formatDate(String? dateString) {
    if (dateString == null ||
        dateString.isEmpty ||
        dateString == false ||
        dateString == "null" ||
        dateString == "-") {
      return "";
    }

    try {
      final cleaned = dateString.replaceAll(RegExp(r':\d+$'), '');
      final iso = cleaned.replaceFirst(' ', 'T');
      final dateTime = DateTime.parse(iso);
      return DateFormat('yyyy-MM-dd').format(dateTime);
    } catch (e) {
      return "";
    }
  }

  String formattedDate(String? dateString) {
    if (dateString == null ||
        dateString.isEmpty ||
        dateString == "null" ||
        dateString == "-") {
      return "";
    }

    try {
      final cleaned = dateString.replaceAll(RegExp(r':\d+$'), '');
      final iso = cleaned.replaceFirst(' ', 'T');
      final dateTime = DateTime.parse(iso);
      return DateFormat('yyyy-MM-dd').format(dateTime);
    } catch (e) {
      return "";
    }
  }

  Future<void> fetchVehicleDetails(int id) async {
    isVehicleDetailsLoading = true;
    notifyListeners();
    try {
      vehicleId = id;
      final odooClient = await OdooSessionManager.callKwWithCompany;

      /// Every name here has to exist on the connected database, because Odoo
      /// fails the whole `search_read` on the first one that doesn't — which
      /// is why this screen rendered empty on Odoo 17 while the vehicle list
      /// (a shorter field list) loaded: `vehicle_range` only exists from
      /// Odoo 18. [OdooFieldSupport] drops whatever this server lacks instead
      /// of branching on a version number, so the same list also survives
      /// Odoo 19+ and databases missing an optional module.
      final List<String> requestedFields = [
        'id',
        'display_name',
        'state_id',
        'model_id',
        'license_plate',
        'vehicle_type',
        'driver_id',
        'future_driver_id',
        'manager_id',
        'category_id',
        'next_assignation_date',
        'frame_type',
        'frame_size',
        'electric_assistance',
        'order_date',
        'acquisition_date',
        'write_off_date',
        'vin_sn',
        'odometer',
        'odometer_unit',
        'location',
        'plan_to_change_car',
        'plan_to_change_bike',
        'plan_to_change_vehicle',
        'horsepower_tax',
        'car_value',
        'net_car_value',
        'residual_value',
        'model_year',
        'seats',
        'doors',
        'color',
        'trailer_hook',
        'fuel_type',
        'transmission',
        'power',
        'vehicle_range',
        'co2',
        'co2_standard',
        'description',
        'tag_ids',

        /// Renamed across series rather than added: newest spelling first,
        /// and the database picks the one it has.
        ..._contractDateFieldCandidates,
      ];

      final List<String> fields = await OdooFieldSupport.filterFields(
        'fleet.vehicle',
        requestedFields,
      );
      supportsVehicleRange = fields.contains('vehicle_range');
      supportsHorsepowerTax = fields.contains('horsepower_tax');

      final List<dynamic> response = await odooClient({
        'model': 'fleet.vehicle',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['id', '=', id],
          ],
          'fields': fields,
        },
      });

      if (response.isEmpty) {
        modelFleetVehicleDetails = ModelFleetVehicleDetails(
          length: 0,
          records: [],
        );

        isVehicleDetailsLoading = false;
        notifyListeners();
        return;
      }

      modelFleetVehicleDetails = ModelFleetVehicleDetails.fromJson(response);
      final vehicle = modelFleetVehicleDetails!.records.first;
      selectedVehicleType = normalizeVehicleType(vehicle.vehicleType);
      if (selectedVehicleType == 'bike') {
        await loadBikeFrameTypes();
      }

      _assignedVehicleToController(vehicle);

      final List<dynamic> tagResponse = await odooClient({
        'model': 'fleet.vehicle.tag',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': ['id', 'name', 'color'],
        },
      });

      final Map<int, TagItem> tagMap = {
        for (final e in tagResponse)
          e['id']: TagItem(
            id: e['id'],
            name: e['name'],
            color: e['color'] ?? 0,
          ),
      };

      vehicleTags = vehicle.tagIds
          .where((id) => tagMap.containsKey(id))
          .map((id) => tagMap[id]!)
          .toList();
      selectedTags = vehicleTags
          .map((t) => FleetTagItem(id: t.id, name: t.name, color: t.color))
          .toList();
      tagsController.text = selectedTags.map((e) => e.name).join(", ");
      await fetchVehiclesList();

      try {
        selectedVehicle = _vehicleList.firstWhere(
          (v) => v.id == vehicle.model.id,
        );
      } catch (_) {
        selectedVehicle = null;
      }
      notifyListeners();
    } catch (e) {
      modelFleetVehicleDetails = null;
      vehicleTags = [];
    } finally {
      isVehicleDetailsLoading = false;
      notifyListeners();
    }
  }

  String normalizeVehicleType(String? type) {
    if (type == null) return '';
    final t = type.toLowerCase().trim();
    if (t.contains('bike') || t.contains('motor')) return 'bike';
    if (t.contains('car')) return 'car';
    return '';
  }

  void setSelectedVehicleDetailsLog(int index) {
    isTaxInfoEdit = false;
    isModelInfoEdit = false;
    isNotesInfoEdit = false;
    selectedVehicleDetailsIndex = index;
    reassignFromModel();
    notifyListeners();
  }

  void reassignFromModel() {
    if (modelFleetVehicleDetails == null ||
        modelFleetVehicleDetails!.records.isEmpty)
      return;

    _assignedVehicleToController(modelFleetVehicleDetails!.records.first);
  }

  void clearControllers() {
    horsePowerTaxationController.clear();
    firstContractDateController.clear();
    catalogValueController.clear();
    purchaseValueController.clear();
    residualValueController.clear();

    modelYearController.clear();
    modelSeatingCapacityController.clear();
    modelNoOfDoorsController.clear();
    modelColorController.clear();

    engineFuelTypeController.clear();
    engineTransmissionController.clear();
    enginePowerController.clear();
    engineRangeController.clear();
    engineC02EmissionController.clear();
    engineEmissionStandardController.clear();
  }

  /// Formats [date] the exact same way [chooseDate] always has
  /// (`yyyy-MM-dd`, matching what Odoo's `create`/`write` payload expects for
  /// `next_assignation_date`/`order_date`/`acquisition_date`/`write_off_date`),
  /// so [MoboDateField]'s `onChanged` callbacks stay byte-for-byte compatible
  /// with the old `chooseDate` flow. `null` clears the field.
  String _formatControllerDate(DateTime? date) {
    return date == null ? '' : DateFormat('yyyy-MM-dd').format(date);
  }

  void setAssignedDate(DateTime? date) {
    assignedDateController.text = _formatControllerDate(date);
    notifyListeners();
  }

  void setOrderDate(DateTime? date) {
    orderDateController.text = _formatControllerDate(date);
    notifyListeners();
  }

  void setRegistrationDate(DateTime? date) {
    registrationDateController.text = _formatControllerDate(date);
    notifyListeners();
  }

  void setCancellationDate(DateTime? date) {
    cancellationDateController.text = _formatControllerDate(date);
    notifyListeners();
  }

  Future<void> chooseDate(
    BuildContext context,
    TextEditingController textController,
  ) async {
    final DateTime today = DateTime.now();

    final DateTime safeInitialDate = initialDate.isBefore(today)
        ? today
        : initialDate;

    final DateTime? pickedDate = await MoboDatePicker.show(
      context: context,
      initialDate: safeInitialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (pickedDate != null) {
      initialDate = pickedDate;
      textController.text =
          "${pickedDate.year}-${pickedDate.month.toString().padLeft(2, '0')}-${pickedDate.day.toString().padLeft(2, '0')}";
      notifyListeners();
    }
  }

  /// Message from the last failed create/update, so a server-side refusal
  /// (access rights, a required field, a multi-company rule) reaches the user
  /// instead of collapsing into a bare "adding failed".
  String? saveErrorMessage;

  /// Human-readable text for whatever [addNewVehicleDetails] /
  /// [updateVehicleDetails] caught. Odoo sends its `UserError`/`AccessError`
  /// text inside the exception, which is the part worth showing.
  String _describeSaveError(Object e) {
    final raw = e is OdooException ? e.message : e.toString();
    final cleaned = raw
        .replaceAll(RegExp(r'^OdooException:\s*'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'Unknown error';
    return cleaned.length > 200 ? '${cleaned.substring(0, 200)}…' : cleaned;
  }

  /// Id of the vehicle the last successful [addNewVehicleDetails] created, so
  /// the page can attach files picked before it existed.
  int? createdVehicleId;

  Future<bool> addNewVehicleDetails() async {
    if (isVehiclesDetailsUpdating) return false;
    if (!validateVehicleModel()) return false;
    try {
      saveErrorMessage = null;
      isVehiclesDetailsUpdating = true;
      notifyListeners();
      final odooClient = await OdooSessionManager.callKwWithCompany;

      /// Whichever spelling this database has, or `null` if it has neither —
      /// see [_contractDateFieldCandidates].
      final String? contractDateField = await OdooFieldSupport.firstAvailable(
        'fleet.vehicle',
        _contractDateFieldCandidates,
      );

      final Map<String, dynamic> values = {
        if (selectedVehicle?.id != null) 'model_id': selectedVehicle!.id,
        if (vehicleCategoryItem != null) 'category_id': vehicleCategoryItem!.id,

        'license_plate': licensePlateController.text.trim().isEmpty
            ? false
            : licensePlateController.text.trim(),
        'tag_ids': selectedTags.isEmpty
            ? [
                [5, 0, 0],
              ]
            : [
                [6, 0, selectedTags.map((e) => e.id).toList()],
              ],
        'next_assignation_date': assignedDateController.text.trim().isEmpty
            ? false
            : assignedDateController.text.trim(),
        'order_date': orderDateController.text.trim().isEmpty
            ? false
            : orderDateController.text.trim(),
        'acquisition_date': registrationDateController.text.trim().isEmpty
            ? false
            : registrationDateController.text.trim(),
        'write_off_date': cancellationDateController.text.trim().isEmpty
            ? false
            : cancellationDateController.text.trim(),
        'vin_sn': chassisNumberController.text.trim().isEmpty
            ? false
            : chassisNumberController.text.trim(),
        'odometer': lastOdometerController.text.trim().isEmpty
            ? false
            : double.tryParse(lastOdometerController.text.trim()),
        'location': locationController.text.trim().isEmpty
            ? false
            : locationController.text.trim(),
        'horsepower_tax': horsePowerTaxationController.text.trim().isEmpty
            ? false
            : double.tryParse(horsePowerTaxationController.text.trim()),

        'car_value': catalogValueController.text.trim().isEmpty
            ? false
            : double.tryParse(catalogValueController.text.trim()),
        'net_car_value': purchaseValueController.text.trim().isEmpty
            ? false
            : double.tryParse(purchaseValueController.text.trim()),
        'residual_value': residualValueController.text.trim().isEmpty
            ? false
            : double.tryParse(residualValueController.text.trim()),
        'description': vehicleDetailsNotes.text.trim().isEmpty
            ? false
            : vehicleDetailsNotes.text.trim(),
        'seats': modelSeatingCapacityController.text.trim().isEmpty
            ? false
            : int.tryParse(modelSeatingCapacityController.text.trim()),

        'doors': modelNoOfDoorsController.text.trim().isEmpty
            ? false
            : int.tryParse(modelNoOfDoorsController.text.trim()),

        'color': modelColorController.text.trim().isEmpty
            ? false
            : modelColorController.text.trim(),
        'plan_to_change_car': selectedVehicleType == 'car'
            ? _planToChangeCar
            : false,
        'plan_to_change_bike': selectedVehicleType == 'bike'
            ? _planToChangeBike
            : false,

        /// Odoo 20's single flag (the two above are dropped there, and this one
        /// elsewhere, by `pruneValues`).
        'plan_to_change_vehicle': selectedVehicleType == 'car'
            ? _planToChangeCar
            : selectedVehicleType == 'bike'
            ? _planToChangeBike
            : false,
        'trailer_hook': _isChecked,
        'power': enginePowerController.text.trim().isEmpty
            ? false
            : double.tryParse(enginePowerController.text.trim()),
        'model_year': modelYearController.text.trim().isEmpty
            ? false
            : modelYearController.text.trim(),
        if (selectedFuelTypeKey != null) 'fuel_type': selectedFuelTypeKey,
        if (selectedTransmissionTypeKey != null)
          'transmission': selectedTransmissionTypeKey,

        'vehicle_range': engineRangeController.text.trim().isEmpty
            ? false
            : int.tryParse(engineRangeController.text.trim()),
        'co2': engineC02EmissionController.text.trim().isEmpty
            ? false
            : double.tryParse(engineC02EmissionController.text.trim()),

        'co2_standard': engineEmissionStandardController.text.trim().isEmpty
            ? false
            : engineEmissionStandardController.text.trim(),
        'driver_id': _idOrFalse(driverId),
        'future_driver_id': _idOrFalse(futureDriverId),
        'manager_id': _idOrFalse(fleetManagerId),
        if (selectedVehicleType == 'bike') ...{
          'frame_type': selectedBikeFrameTypeKey ?? false,
          'frame_size': bikeFrameSizeController.text.trim().isEmpty
              ? false
              : int.tryParse(bikeFrameSizeController.text.trim()),
          'electric_assistance': _hasElectricAssistance,
        },
      };

      /// Same reason as the `write` in [updateVehicleDetails]: one key the
      /// model doesn't define (`vehicle_range` on Odoo 17) rejects the whole
      /// create, so the vehicle would never be added at all.
      final Map<String, dynamic> supportedValues =
          await OdooFieldSupport.pruneValues('fleet.vehicle', values);

      final int newVehicleId = await odooClient({
        'model': 'fleet.vehicle',
        'method': 'create',
        'args': [supportedValues],
        'kwargs': {},
      });
      if (newVehicleId <= 0) return false;
      createdVehicleId = newVehicleId;

      final String contractDate = firstContractDateController.text.trim();
      if (contractDate.isNotEmpty) {
        if (contractDateField != null) {
          await odooClient({
            'model': 'fleet.vehicle',
            'method': 'write',
            'args': [
              [newVehicleId],
              {contractDateField: contractDate},
            ],
            'kwargs': {},
          });
        } else {
          /// No such field on this database — record the date as an actual
          /// contract log instead, which is where a series without the
          /// denormalised field keeps it.
          await odooClient({
            'model': 'fleet.vehicle.log.contract',
            'method': 'create',
            'args': [
              {'vehicle_id': newVehicleId, 'start_date': contractDate},
            ],
            'kwargs': {},
          });
        }
      }

      return true;
    } catch (e) {
      saveErrorMessage = _describeSaveError(e);
      return false;
    } finally {
      /// Must mirror [updateVehicleDetails]: every exit path has to clear this,
      /// or a failed create leaves the Save button permanently disabled — the
      /// page's own `clearLoading()` only runs on the success branch.
      isVehiclesDetailsUpdating = false;
      notifyListeners();
    }
  }

  void clearLoading() {
    isVehiclesDetailsUpdating = false;
    notifyListeners();
  }

  String displayValue(String? value) {
    if (value == null) return "-";
    if (value.trim().isEmpty) return "-";
    if (value.toLowerCase() == 'null') return "-";
    return value;
  }

  /// A many2one value for a write: the id, or `false` to clear it.
  ///
  /// Never `0`: Odoo stores that as a real (non-existent) record id, and on
  /// Odoo 20 `hr_fleet`'s `_compute_future_driver_employee_id` then crashes
  /// with `AttributeError: 'int' object has no attribute 'origin'`, failing
  /// the whole save.
  /// What the odometer field held when the vehicle was loaded. `odometer` is
  /// a computed field whose inverse CREATES a new odometer log on every
  /// write, so it is only sent when the user actually changed it — otherwise
  /// each unrelated save would add a duplicate log entry.
  String _loadedOdometer = "";
  bool get _odometerChanged {
    final text = lastOdometerController.text.trim();
    if (text.isEmpty) return false;
    final now = double.tryParse(text);
    final before = double.tryParse(_loadedOdometer);
    return now != null && now != before;
  }

  dynamic _idOrFalse(int? id) => (id == null || id <= 0) ? false : id;

  Future<bool> updateVehicleDetails() async {
    if (isVehiclesDetailsUpdating) return false;
    if (!validateVehicleModel()) return false;

    try {
      saveErrorMessage = null;
      isVehiclesDetailsUpdating = true;
      notifyListeners();

      final odooClient = await OdooSessionManager.callKwWithCompany;

      /// Whichever spelling this database has (see
      /// [_contractDateFieldCandidates]). `null` means it has neither, in
      /// which case the key is simply left out rather than guessed at.
      final String? contractDateField = await OdooFieldSupport.firstAvailable(
        'fleet.vehicle',
        _contractDateFieldCandidates,
      );

      final Map<String, dynamic> values = {
        if (selectedVehicle?.id != null) 'model_id': selectedVehicle!.id,

        if (vehicleCategoryItem != null) 'category_id': vehicleCategoryItem!.id,

        'license_plate': licensePlateController.text.trim().isEmpty
            ? false
            : licensePlateController.text.trim(),

        'tag_ids': selectedTags.isEmpty
            ? [
                [5, 0, 0],
              ]
            : [
                [6, 0, selectedTags.map((e) => e.id).toList()],
              ],

        'next_assignation_date': assignedDateController.text.trim().isEmpty
            ? false
            : assignedDateController.text.trim(),

        'order_date': orderDateController.text.trim().isEmpty
            ? false
            : orderDateController.text.trim(),
        if (contractDateField != null)
          contractDateField: firstContractDateController.text.trim().isEmpty
              ? false
              : firstContractDateController.text.trim(),

        'acquisition_date': registrationDateController.text.trim().isEmpty
            ? false
            : registrationDateController.text.trim(),

        'write_off_date': cancellationDateController.text.trim().isEmpty
            ? false
            : cancellationDateController.text.trim(),

        'vin_sn': chassisNumberController.text.trim().isEmpty
            ? false
            : chassisNumberController.text.trim(),

        if (_odometerChanged)
          'odometer': double.tryParse(lastOdometerController.text.trim()),

        'location': locationController.text.trim().isEmpty
            ? false
            : locationController.text.trim(),

        'horsepower_tax': horsePowerTaxationController.text.trim().isEmpty
            ? false
            : double.tryParse(horsePowerTaxationController.text.trim()),

        'car_value': catalogValueController.text.trim().isEmpty
            ? false
            : double.tryParse(catalogValueController.text.trim()),

        'net_car_value': purchaseValueController.text.trim().isEmpty
            ? false
            : double.tryParse(purchaseValueController.text.trim()),

        'residual_value': residualValueController.text.trim().isEmpty
            ? false
            : double.tryParse(residualValueController.text.trim()),

        'description': vehicleDetailsNotes.text.trim().isEmpty
            ? false
            : vehicleDetailsNotes.text.trim(),

        'seats': modelSeatingCapacityController.text.trim().isEmpty
            ? false
            : int.tryParse(modelSeatingCapacityController.text.trim()),

        'doors': modelNoOfDoorsController.text.trim().isEmpty
            ? false
            : int.tryParse(modelNoOfDoorsController.text.trim()),

        'color': modelColorController.text.trim().isEmpty
            ? false
            : modelColorController.text.trim(),

        'model_year': modelYearController.text.trim().isEmpty
            ? false
            : modelYearController.text.trim(),

        'plan_to_change_car': selectedVehicleType == 'car'
            ? _planToChangeCar
            : false,

        'plan_to_change_bike': selectedVehicleType == 'bike'
            ? _planToChangeBike
            : false,

        /// Odoo 20's single flag (the two above are dropped there, and this one
        /// elsewhere, by `pruneValues`).
        'plan_to_change_vehicle': selectedVehicleType == 'car'
            ? _planToChangeCar
            : selectedVehicleType == 'bike'
            ? _planToChangeBike
            : false,

        'trailer_hook': _isChecked,

        if (selectedFuelTypeKey != null) 'fuel_type': selectedFuelTypeKey,
        if (selectedTransmissionTypeKey != null)
          'transmission': selectedTransmissionTypeKey,

        'power': enginePowerController.text.trim().isEmpty
            ? false
            : double.tryParse(enginePowerController.text.trim()),

        'vehicle_range': engineRangeController.text.trim().isEmpty
            ? false
            : int.tryParse(engineRangeController.text.trim()),

        'co2': engineC02EmissionController.text.trim().isEmpty
            ? false
            : double.tryParse(engineC02EmissionController.text.trim()),

        'co2_standard': engineEmissionStandardController.text.trim().isEmpty
            ? false
            : engineEmissionStandardController.text.trim(),

        'driver_id': _idOrFalse(driverId),
        'future_driver_id': _idOrFalse(futureDriverId),
        'manager_id': _idOrFalse(fleetManagerId),

        if (selectedVehicleType == 'bike') ...{
          'frame_type': selectedBikeFrameTypeKey ?? false,
          'frame_size': bikeFrameSizeController.text.trim().isEmpty
              ? false
              : int.tryParse(bikeFrameSizeController.text.trim()),
          'electric_assistance': _hasElectricAssistance,
        },
      };

      /// A `write` fails in full on the first key the model doesn't define,
      /// exactly like a read — so an Odoo 17 database would reject the whole
      /// save over `vehicle_range` alone, losing every other edit on the form.
      final Map<String, dynamic> supportedValues =
          await OdooFieldSupport.pruneValues('fleet.vehicle', values);

      final bool updated = await odooClient({
        'model': 'fleet.vehicle',
        'method': 'write',
        'args': [
          [vehicleId],
          supportedValues,
        ],
        'kwargs': {},
      });

      if (!updated) return false;

      return true;
    } catch (e) {
      saveErrorMessage = _describeSaveError(e);
      return false;
    } finally {
      isVehiclesDetailsUpdating = false;
      notifyListeners();
    }
  }

  final List<int> yearsList = List.generate(
    DateTime.now().year - 1950,
    (index) => 1951 + index,
  ).reversed.toList();

  vehicleDetailsProvider() {
    filteredYears = yearsList;
  }

  void toggleYearDropdown() {
    showYearDropdown = !showYearDropdown;
    notifyListeners();
  }

  void filterYears(String query) {
    if (query.isEmpty) {
      filteredYears = yearsList;
    } else {
      filteredYears = yearsList
          .where((year) => year.toString().contains(query.trim()))
          .toList();
    }
    notifyListeners();
  }

  void selectYear(int year) {
    modelYearController.text = year.toString();
    showYearDropdown = false;
    notifyListeners();
  }

  /// Fuel Type Selection

  Future<void> loadFuelTypes() async {
    if (isFuelTypeLoading) return;

    try {
      isFuelTypeLoading = true;
      fuelTypeError = false;
      notifyListeners();

      final rawList = await FetchFleetManager.fetchFuelTypesRaw();

      fuelTypes = rawList
          .map(
            (e) => FuelTypeSelectionItem(
              key: e[0].toString(),
              label: e[1].toString(),
            ),
          )
          .toList();

      filteredFuelTypes = fuelTypes;
    } catch (e) {
      fuelTypeError = true;
    } finally {
      isFuelTypeLoading = false;
      notifyListeners();
    }
  }

  void filterFuelTypes(String value) {
    filteredFuelTypes = fuelTypes
        .where((e) => e.label.toLowerCase().contains(value.toLowerCase()))
        .toList();
    notifyListeners();
  }

  void toggleFuelTypeDropdown() {
    showFuelTypeDropdown = !showFuelTypeDropdown;
    notifyListeners();
  }

  void selectFuelType(FuelTypeSelectionItem item) {
    engineFuelTypeController.text = item.label;
    selectedFuelTypeKey = item.key;
    showFuelTypeDropdown = false;
    notifyListeners();
  }

  /// Transmission Type Selection

  Future<void> loadTransmissionTypes() async {
    if (isTransmissionTypeLoading || transmissionTypes.isNotEmpty) return;

    try {
      isTransmissionTypeLoading = true;
      transmissionTypeError = false;
      notifyListeners();

      final rawList = await FetchFleetManager.fetchTransmissionTypeRaw();

      transmissionTypes = rawList
          .map(
            (e) => TransmissionTypeSelectionItem(
              key: e[0].toString(),
              label: e[1].toString(),
            ),
          )
          .toList();

      filteredTransmissionTypes = transmissionTypes;
    } catch (e) {
      transmissionTypeError = true;
    } finally {
      isTransmissionTypeLoading = false;
      notifyListeners();
    }
  }

  void filterTransmissionTypes(String value) {
    filteredTransmissionTypes = transmissionTypes
        .where((e) => e.label.toLowerCase().contains(value.toLowerCase()))
        .toList();
    notifyListeners();
  }

  Future<void> toggleTransmissionTypeDropDown() async {
    final opening = !showTransmissionDropDown;
    showTransmissionDropDown = !showTransmissionDropDown;
    notifyListeners();

    if (opening && transmissionTypes.isEmpty) {
      await loadTransmissionTypes();
    }
  }

  void selectTransmissionType(TransmissionTypeSelectionItem item) {
    engineTransmissionController.text = item.label;
    selectedTransmissionTypeKey = item.key;
    showTransmissionDropDown = false;
    notifyListeners();
  }

  String formatTextDate(String? date) {
    if (date == null || date.isEmpty || date == "false") {
      return "";
    }
    try {
      return AppDate.format(DateTime.parse(date));
    } catch (e) {
      return "";
    }
  }

  /// Close All dropdowns
  void closeAllDropdowns() {
    showVehicleList = false;
    showDriverList = false;
    showFutureDriverList = false;
    showVehicleCategoryList = false;
    showFleetManagerList = false;
    showYearDropdown = false;
    showFuelTypeDropdown = false;
    showTransmissionDropDown = false;
    showTagsList = false;
    showBikeFrameTypeDropdown = false;
    notifyListeners();
  }

  bool isAssignmentDateEdit = false;

  void toggleAssignmentDateEdit() {
    isAssignmentDateEdit = !isAssignmentDateEdit;
    notifyListeners();
  }

  bool isOrderDateEdit = false;

  void toggleOrderDateEdit() {
    isOrderDateEdit = !isOrderDateEdit;
    notifyListeners();
  }

  void clearOnLogout() {
    selectedVehicleDetailsIndex = 0;

    isTaxInfoEdit = false;
    isModelInfoEdit = false;
    isNotesInfoEdit = false;
    isAssignmentDateEdit = false;
    isOrderDateEdit = false;

    closeAllDropdowns();

    ///  Business selections
    vehicleId = null;
    driverId = null;
    futureDriverId = null;
    fleetManagerId = null;

    selectedVehicle = null;
    selectedDriver = null;
    selectedFutureDriver = null;
    selectedFleetManager = null;
    vehicleCategoryItem = null;

    selectedFuelTypeKey = null;
    selectedTransmissionTypeKey = null;
    selectedBikeFrameTypeKey = null;

    selectedVehicleType = null;
    _isCarAvailable = true;
    _planToChangeCar = false;
    _planToChangeBike = false;
    _hasElectricAssistance = false;
    _isChecked = false;

    ///  Cached API data
    modelFleetVehicleDetails = null;
    modelFleetVehicleTags = null;
    _vehicleList = const [];
    _search = '';
    modelVehicleCategory = null;
    modelSeparateDriverList = null;
    _driverResults = [];
    _futureDriverResults = [];
    modelFetchFleetManager = null;

    vehicleTags.clear();
    selectedTags.clear();
    bikeFrameTypes.clear();
    filteredBikeFrameTypes.clear();
    fuelTypes.clear();
    filteredFuelTypes.clear();
    transmissionTypes.clear();
    filteredTransmissionTypes.clear();
    filteredYears.clear();

    ///  Controllers
    clearAllControllers();

    ///  Loading flags
    isVehicleDetailsLoading = false;
    isVehicleLoading = false;
    isTagsLoading = false;
    isDriverLoading = false;
    isFutureDriverLoading = false;
    isFleetManagerLoading = false;
    isFuelTypeLoading = false;
    isTransmissionTypeLoading = false;
    isBikeFrameTypeLoading = false;
    isVehiclesDetailsUpdating = false;
    initialDate = DateTime.now();
    notifyListeners();
  }

  @override
  void dispose() {
    _tagsSearchDebounce?.cancel();
    _vehicleRemote.dispose();
    _categoryRemote.dispose();
    _driverRemote.dispose();
    _futureDriverRemote.dispose();
    _fleetManagerRemote.dispose();
    vehicleController.dispose();
    categoryController.dispose();
    fleetManagerController.dispose();
    futureDriverController.dispose();
    driverController.dispose();
    licensePlateController.dispose();
    chassisNumberController.dispose();
    lastOdometerController.dispose();
    locationController.dispose();
    tagsController.dispose();
    assignedDateController.dispose();
    orderDateController.dispose();
    registrationDateController.dispose();
    cancellationDateController.dispose();
    horsePowerTaxationController.dispose();
    firstContractDateController.dispose();
    catalogValueController.dispose();
    purchaseValueController.dispose();
    residualValueController.dispose();
    modelYearController.dispose();
    modelSeatingCapacityController.dispose();
    modelNoOfDoorsController.dispose();
    modelColorController.dispose();
    engineFuelTypeController.dispose();
    engineTransmissionController.dispose();
    enginePowerController.dispose();
    engineRangeController.dispose();
    engineC02EmissionController.dispose();
    engineEmissionStandardController.dispose();
    bikeFrameTypeController.dispose();
    bikeFrameSizeController.dispose();
    vehicleDetailsNotes.dispose();
    super.dispose();
  }
}
