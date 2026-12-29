import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/services/odoo_field_support.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/core/utils/app_date.dart';
import 'package:mobo_projects/core/utils/odoo_error_text.dart';
import 'package:mobo_projects/core/utils/page_cursor.dart';
import 'package:mobo_projects/core/utils/remote_search.dart';
import 'package:mobo_projects/core/widgets/mobo_date_picker.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart';
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';
import 'package:mobo_projects/features/vehicles_details/vehicle_form_values.dart';
import 'package:mobo_projects/models/model_fetch_fleet_manager.dart';
import 'package:mobo_projects/models/model_fetch_vehicle_category.dart';
import 'package:mobo_projects/models/model_fetched_fleet_fuel_type_selections.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_details.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_state.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_tags.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart'
    show VehicleModelItem;

/// Loads and saves one vehicle, with the pickers of its form.
class VehiclesDetailsProvider extends ChangeNotifier with PagedLoading {
  /// Paging for the picker dropdowns: one page per fetch, and a scroll to the
  /// end of a list asks for the next (see [PageCursor]). Fleet managers come
  /// back 50 at a time, the rest 20.
  final PageCursor _modelPage = PageCursor();
  final PageCursor _categoryPage = PageCursor();
  final PageCursor _driverPage = PageCursor();
  final PageCursor _futureDriverPage = PageCursor();
  final PageCursor _managerPage = PageCursor(pageSize: 50);

  bool get isModelLoadingMore => _modelPage.loadingMore;
  bool get isCategoryLoadingMore => _categoryPage.loadingMore;
  bool get isDriverLoadingMore => _driverPage.loadingMore;
  bool get isFutureDriverLoadingMore => _futureDriverPage.loadingMore;
  bool get isManagerLoadingMore => _managerPage.loadingMore;

  /// Names of the vehicle's "first contract date": Odoo 19 renamed
  /// `first_contract_date` to `contract_date_start`.
  static const List<String> _contractDateFieldCandidates = [
    'contract_date_start',
    'first_contract_date',
  ];

  /// The one of [_contractDateFieldCandidates] this database has.
  String _contractDateField = _contractDateFieldCandidates.first;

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

  /// Whether this database has `fleet.vehicle.order_date` (Odoo 17+). Hidden
  /// when absent, like the two above.
  bool supportsOrderDate = true;

  /// Whether `fleet.vehicle.power` takes decimals: it was a whole number up to
  /// Odoo 18.
  bool powerTakesDecimals = true;

  /// Resolves optional-field support without needing a vehicle record, so the
  /// create form (which never runs `fetchVehicleDetails`) hides them too.
  Future<void> resolveFieldSupport() async {
    final available = await OdooFieldSupport.fieldsOf('fleet.vehicle');
    final major = await OdooSessionManager.getServerMajorVersion();
    if (available.isEmpty) {
      /// The probe failed, so fall back to what is known for certain: showing
      /// an input the save then rejects is worse than hiding it.
      if (major >= 20) supportsHorsepowerTax = false;
      if (major == 16) supportsOrderDate = false;
    } else {
      supportsVehicleRange = available.contains('vehicle_range');
      supportsHorsepowerTax = available.contains('horsepower_tax');
      supportsOrderDate = available.contains('order_date');
    }
    powerTakesDecimals = major == 0 || major >= 19;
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

  /// Why the vehicle could not be loaded, or null.
  String? detailsError;

  /// Goes up with every load, so only the newest answer fills the form.
  int _detailsRequest = 0;

  /// The vehicle the form was filled from. Null until its load succeeded, and
  /// [updateVehicleDetails] saves to no other.
  int? _loadedVehicleId;

  /// [_formValues] as they were when the form was filled. A save sends what
  /// differs from this.
  Map<String, dynamic> _loadedValues = const {};

  /// The text of the choice each picker holds. Any other text in the field was
  /// typed without choosing something.
  final Map<TextEditingController, String> _chosenText = {};

  /// The vehicle's picture from Odoo (its own `image_*` field, which Odoo
  /// fills from the vehicle model when the vehicle has none). Null when the
  /// record has no image — the header then falls back to the stock car/bike
  /// artwork.
  Uint8List? vehicleImageBytes;

  static Uint8List? _decodeOdooImage(Map<dynamic, dynamic> record) {
    for (final key in const ['image_256', 'image_128']) {
      final value = record[key];
      if (value is String && value.isNotEmpty) {
        try {
          final bytes = base64Decode(value);
          if (bytes.length >= 500) return bytes;
        } on FormatException {
          // Not an image: the next size may be, or the stock artwork is shown.
        }
      }
    }
    return null;
  }

  ModelFleetVehicleTags? modelFleetVehicleTags;
  List<VehicleModelItem> _vehicleList = const [];
  VehicleModelItem? selectedVehicle;
  VehicleCategoryItem? vehicleCategoryItem;
  ModelFleetVehicleState? modelVehicleState;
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

  /// A copy, never the master list itself — clearing or filtering this must
  /// not empty [yearsList].
  late List<int> filteredYears = List<int>.of(yearsList);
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

  /// Whether the last load of a picker's options failed.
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
      _showBikeFrameTypeLabel();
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
    _choose(bikeFrameTypeController, item.label);
    selectedBikeFrameTypeKey = item.key;
    showBikeFrameTypeDropdown = false;
    notifyListeners();
  }

  /// Puts the shared provider into a blank "new vehicle" state.
  ///
  /// The provider outlives every screen that uses it, so whatever the details
  /// or edit screen last loaded — the vehicle id, its driver/manager ids, the
  /// cached record, search results, open dropdowns, a previous save's error —
  /// would otherwise still be there and get saved into (or shown on) the new
  /// vehicle. [notify] is false when called from `initState`, where telling
  /// listeners mid-build is an error; the state is already blank before the
  /// first frame, so nothing needs repainting.
  void initializeAddVehicle({bool notify = true}) {
    /// A vehicle that is still loading must not fill the new form.
    _detailsRequest++;
    isVehicleDetailsLoading = false;
    _resetForm();
    if (notify) notifyListeners();
  }

  /// Empties the form and everything that was loaded or chosen for it.
  void _resetForm() {
    clearAllControllers();

    vehicleId = null;
    driverId = null;
    futureDriverId = null;
    fleetManagerId = null;
    createdVehicleId = null;
    saveErrorMessage = null;
    detailsError = null;
    modelFleetVehicleDetails = null;
    vehicleImageBytes = null;

    vehicleTags = [];
    selectedTags = [];
    _tagsSearch = "";
    _vehicleList = const [];
    _search = '';
    _driverResults = [];
    _futureDriverResults = [];
    _modelPage.reset();
    _categoryPage.reset();
    _driverPage.reset();
    _futureDriverPage.reset();
    _managerPage.reset();
    filteredYears = List<int>.of(yearsList);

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
    _planToChangeCar = false;
    _planToChangeBike = false;
    initialDate = DateTime.now();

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

    _loadedVehicleId = null;
    _chosenText.clear();
    _loadedValues = _formValues();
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

  void trailerHitchedToggle(bool? value) {
    if (value == null) return;
    _isChecked = value;
    notifyListeners();
  }

  /// Vehicles Fetching for Dropdown

  /// Results come straight from the server search (see [fetchVehiclesList]).
  List<VehicleModelItem> get filteredVehicles => _vehicleList;

  void selectVehicle(VehicleModelItem vehicle) {
    selectedVehicle = vehicle;
    _choose(vehicleController, vehicle.name);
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
      _chosenText.remove(vehicleController);
      notifyListeners();
    }
    _vehicleRemote.schedule(() => fetchVehiclesList(query: _search));
  }

  Future<void> fetchVehiclesList({String query = ""}) async {
    final token = _vehicleRemote.begin();
    try {
      isVehicleLoading = true;
      _modelPage.loadingMore = false;
      vehicleError = false;
      notifyListeners();
      final result = await FetchFleetManager.fetchVehicleModels(query: query);
      if (!_vehicleRemote.isLatest(token)) return;
      _vehicleList = result;
      _modelPage.startedWith(query, result.length);
    } catch (e) {
      if (!_vehicleRemote.isLatest(token)) return;
      vehicleError = true;
      _vehicleList = const [];
    } finally {
      if (_vehicleRemote.isLatest(token)) {
        isVehicleLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreVehicleModels() => loadMorePage<VehicleModelItem>(
    page: _modelPage,
    remote: _vehicleRemote,
    searching: isVehicleLoading,
    fetchPage: (query, offset) =>
        FetchFleetManager.fetchVehicleModels(query: query, offset: offset),
    append: (next) {
      final known = _vehicleList.map((m) => m.id).toSet();
      _vehicleList = [
        ..._vehicleList,
        ...next.where((m) => !known.contains(m.id)),
      ];
    },
  );

  /// Vehicles Category for Dropdown

  List<VehicleCategoryItem> get filteredCategory => vehicleCategories;

  void selectVehicleCategory(VehicleCategoryItem category) {
    vehicleCategoryItem = category;
    _choose(categoryController, category.name);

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
    saveErrorMessage = null;
    notifyListeners();
    try {
      final odooClient = OdooSessionManager.callKwWithCompany;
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
      selectVehicleCategory(newCategory);
      return true;
    } catch (e) {
      saveErrorMessage = _describeSaveError(e);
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
      _chosenText.remove(categoryController);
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
      _categoryPage.loadingMore = false;
      vehicleCategoryError = false;
      notifyListeners();
      final result = await FetchFleetManager.fetchVehicleCategories(
        query: query,
      );
      if (!_categoryRemote.isLatest(token)) return;
      vehicleCategories = result.records;
      _categoryPage.startedWith(query, result.records.length);
    } catch (e) {
      if (!_categoryRemote.isLatest(token)) return;
      vehicleCategoryError = true;
      vehicleCategories = [];
    } finally {
      if (_categoryRemote.isLatest(token)) {
        isVehicleCategoryLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreVehicleCategories() => loadMorePage<VehicleCategoryItem>(
    page: _categoryPage,
    remote: _categoryRemote,
    searching: isVehicleCategoryLoading,
    fetchPage: (query, offset) async =>
        (await FetchFleetManager.fetchVehicleCategories(
          query: query,
          offset: offset,
        )).records,
    append: (next) {
      /// A category created from this form was added locally, so it can
      /// also turn up in a later page — skip anything already listed.
      final known = vehicleCategories.map((c) => c.id).toSet();
      vehicleCategories = [
        ...vehicleCategories,
        ...next.where((c) => !known.contains(c.id)),
      ];
    },
  );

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

  /// Why the last stage change was refused, or null.
  String? stageError;

  /// Moves [vehicleId] to a different fleet stage (the mobile equivalent of
  /// dragging a card between Kanban columns in Odoo), then reloads the
  /// vehicle so its badge reflects the new stage immediately. When it returns
  /// false, [stageError] says why.
  Future<bool> updateVehicleState({
    required int vehicleId,
    required VehicleStateItem newState,
  }) async {
    if (isVehicleStateUpdating) return false;

    try {
      isVehicleStateUpdating = true;
      stageError = null;
      notifyListeners();

      final odooClient = OdooSessionManager.callKwWithCompany;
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
      stageError = _describeSaveError(e);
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
      modelFleetVehicleTags = null;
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
    saveErrorMessage = null;
    notifyListeners();
    try {
      final odooClient = OdooSessionManager.callKwWithCompany;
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
      saveErrorMessage = _describeSaveError(e);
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
    _choose(driverController, driver.completeName ?? "Unknown");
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
      _chosenText.remove(driverController);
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
      _driverPage.loadingMore = false;
      driverError = false;
      notifyListeners();

      final result = await FetchedFleetDrivers.fetchDrivers(query: query);
      if (!_driverRemote.isLatest(token)) return;
      _driverResults = result.records;
      _driverPage.startedWith(query, result.records.length);
    } catch (e) {
      if (!_driverRemote.isLatest(token)) return;
      driverError = true;
      _driverResults = [];
    } finally {
      if (_driverRemote.isLatest(token)) {
        isDriverLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreDrivers() => loadMorePage<Record>(
    page: _driverPage,
    remote: _driverRemote,
    searching: isDriverLoading,
    fetchPage: (query, offset) async => (await FetchedFleetDrivers.fetchDrivers(
      query: query,
      offset: offset,
    )).records,
    append: (next) {
      final known = _driverResults.map((d) => d.id).toSet();
      _driverResults = [
        ..._driverResults,
        ...next.where((d) => !known.contains(d.id)),
      ];
    },
  );

  /// Future Driving Fetching

  List<Record> get filteredFutureDrivers => _futureDriverResults;

  void selectFutureDriver(Record futureDriver) {
    selectedFutureDriver = futureDriver;
    futureDriverId = futureDriver.id;
    _choose(futureDriverController, futureDriver.completeName ?? "Unknown");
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
      _chosenText.remove(futureDriverController);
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
      _futureDriverPage.loadingMore = false;
      futureDriverError = false;
      notifyListeners();

      final result = await FetchedFleetDrivers.fetchDrivers(query: query);
      if (!_futureDriverRemote.isLatest(token)) return;
      _futureDriverResults = result.records;
      _futureDriverPage.startedWith(query, result.records.length);
    } catch (e) {
      if (!_futureDriverRemote.isLatest(token)) return;
      futureDriverError = true;
      _futureDriverResults = [];
    } finally {
      if (_futureDriverRemote.isLatest(token)) {
        isFutureDriverLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreFutureDrivers() => loadMorePage<Record>(
    page: _futureDriverPage,
    remote: _futureDriverRemote,
    searching: isFutureDriverLoading,
    fetchPage: (query, offset) async => (await FetchedFleetDrivers.fetchDrivers(
      query: query,
      offset: offset,
    )).records,
    append: (next) {
      final known = _futureDriverResults.map((d) => d.id).toSet();
      _futureDriverResults = [
        ..._futureDriverResults,
        ...next.where((d) => !known.contains(d.id)),
      ];
    },
  );

  /// Fleet Manager Fetching

  List<UserRecord> get filteredFleetManagers =>
      modelFetchFleetManager?.records ?? const [];

  void selectFleetManager(UserRecord fleetManager) {
    selectedFleetManager = fleetManager;
    fleetManagerId = fleetManager.id;

    _choose(fleetManagerController, fleetManager.name);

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
    _fleetManagerSearch = value;
    if (value.trim().isEmpty &&
        (selectedFleetManager != null || fleetManagerId != null)) {
      selectedFleetManager = null;
      fleetManagerId = null;
      _chosenText.remove(fleetManagerController);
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
      _managerPage.loadingMore = false;
      fleetManagerError = false;
      notifyListeners();

      final result = await FetchFleetManager.fetchUsers(query: query);
      if (!_fleetManagerRemote.isLatest(token)) return;
      modelFetchFleetManager = result;
      _managerPage.startedWith(query, result.records.length);
    } catch (e) {
      if (!_fleetManagerRemote.isLatest(token)) return;
      fleetManagerError = true;
      modelFetchFleetManager = null;
    } finally {
      if (_fleetManagerRemote.isLatest(token)) {
        isFleetManagerLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreFleetManagers() => loadMorePage<UserRecord>(
    page: _managerPage,
    remote: _fleetManagerRemote,
    searching: isFleetManagerLoading,
    fetchPage: (query, offset) async => (await FetchFleetManager.fetchUsers(
      query: query,
      offset: offset,
    )).records,
    append: (next) {
      final loaded = modelFetchFleetManager?.records ?? const <UserRecord>[];
      final known = loaded.map((u) => u.id).toSet();
      final records = [...loaded, ...next.where((u) => !known.contains(u.id))];
      modelFetchFleetManager = ModelFetchFleetManager(
        length: records.length,
        records: records,
      );
    },
  );

  /// Fills the form with [v] as Odoo has it.
  void _fillForm(VehicleItem v) {
    selectedVehicleType = normalizeVehicleType(v.vehicleType);
    if (v.model.id != null) {
      selectedVehicle = VehicleModelItem(
        id: v.model.id!,
        name: v.model.name,
        vehicleType: v.vehicleType,
      );
    }
    _choose(vehicleController, v.model.name);
    if (v.category.id != null) {
      vehicleCategoryItem = VehicleCategoryItem(
        id: v.category.id!,
        sequence: 0,
        name: v.category.name,
      );
    }
    _choose(categoryController, v.category.name);

    driverId = v.driver.id;
    _choose(driverController, v.driver.name);
    futureDriverId = v.futureDriver.id;
    _choose(futureDriverController, v.futureDriver.name);
    fleetManagerId = v.manager.id;
    _choose(fleetManagerController, v.manager.name);

    assignedDateController.text = _formatControllerDate(v.nextAssignationDate);
    orderDateController.text = _formatControllerDate(v.orderDate);
    registrationDateController.text = _formatControllerDate(v.acquisitionDate);
    cancellationDateController.text = _formatControllerDate(v.writeOffDate);
    firstContractDateController.text = _formatControllerDate(
      v.contractDateStart,
    );

    licensePlateController.text = v.licensePlate;
    chassisNumberController.text = v.vinSn;
    locationController.text = v.location;
    lastOdometerController.text = plainNumber(v.odometer);
    horsePowerTaxationController.text = plainNumber(v.horsepowerTax);
    catalogValueController.text = plainNumber(v.carValue);
    purchaseValueController.text = plainNumber(v.netCarValue);
    residualValueController.text = plainNumber(v.residualValue);

    _choose(modelYearController, v.modelYear);
    modelSeatingCapacityController.text = plainNumber(v.seats);
    modelNoOfDoorsController.text = plainNumber(v.doors);
    modelColorController.text = v.color;
    _isChecked = v.trailerHook;
    _planToChangeCar = isCar && v.planToChangeCar;
    _planToChangeBike = isBike && v.planToChangeBike;

    /// The stored key is what a save sends; its label replaces it in the field
    /// as soon as the options are loaded.
    selectedFuelTypeKey = v.fuelType.isEmpty ? null : v.fuelType;
    _choose(engineFuelTypeController, v.fuelType);
    _showFuelTypeLabel();
    selectedTransmissionTypeKey = v.transmission.isEmpty
        ? null
        : v.transmission;
    _choose(engineTransmissionController, v.transmission);
    _showTransmissionLabel();
    selectedBikeFrameTypeKey = v.frameType.isEmpty ? null : v.frameType;
    _choose(bikeFrameTypeController, v.frameType);
    _showBikeFrameTypeLabel();

    enginePowerController.text = plainNumber(v.power);
    engineRangeController.text = plainNumber(v.vehicleRange);
    engineC02EmissionController.text = plainNumber(v.co2);
    engineEmissionStandardController.text = v.co2Standard;
    bikeFrameSizeController.text = v.frameSize > 0
        ? plainNumber(v.frameSize)
        : '';
    _hasElectricAssistance = v.electricAssistance;

    vehicleDetailsNotes.text = notesToText(v.description);
  }

  /// Puts [text] in a picker's field as the choice it holds.
  void _choose(TextEditingController controller, String text) {
    controller.text = text;
    _chosenText[controller] = text.trim();
  }

  void _showFuelTypeLabel() => _showLabel(
    engineFuelTypeController,
    selectedFuelTypeKey,
    {for (final item in fuelTypes) item.key: item.label},
  );

  void _showTransmissionLabel() => _showLabel(
    engineTransmissionController,
    selectedTransmissionTypeKey,
    {for (final item in transmissionTypes) item.key: item.label},
  );

  void _showBikeFrameTypeLabel() => _showLabel(
    bikeFrameTypeController,
    selectedBikeFrameTypeKey,
    {for (final item in bikeFrameTypes) item.key: item.label},
  );

  /// Replaces a stored [key] with its label, unless the user changed the field.
  void _showLabel(
    TextEditingController controller,
    String? key,
    Map<String, String> labels,
  ) {
    final label = labels[key];
    if (label != null && controller.text == key) _choose(controller, label);
  }

  /// The loaded notes as Odoo's HTML, for showing them with their formatting.
  String get notesHtml {
    final records = modelFleetVehicleDetails?.records ?? const [];
    return records.isEmpty ? '' : records.first.description;
  }

  /// The form in the shape Odoo stores it, with `false` for an empty field.
  ///
  /// Text that is not a number stays text: it then counts as a change, and
  /// [_formProblem] names the field.
  Map<String, dynamic> _formValues() {
    dynamic text(TextEditingController controller) {
      final value = controller.text.trim();
      return value.isEmpty ? false : value;
    }

    dynamic number(TextEditingController controller) {
      final value = controller.text.trim();
      return value.isEmpty ? false : num.tryParse(value) ?? value;
    }

    /// A picker with an emptied field holds nothing any more.
    ///
    /// Never `0`: Odoo stores that as a real (non-existent) record id, and on
    /// Odoo 20 `hr_fleet`'s `_compute_future_driver_employee_id` then crashes
    /// with `AttributeError: 'int' object has no attribute 'origin'`, failing
    /// the whole save.
    dynamic choice(TextEditingController controller, Object? value) =>
        controller.text.trim().isEmpty || value == 0 ? false : value ?? false;

    final notes = vehicleDetailsNotes.text.trim();
    return {
      'model_id': choice(vehicleController, selectedVehicle?.id),
      'category_id': choice(categoryController, vehicleCategoryItem?.id),
      'license_plate': text(licensePlateController),
      'tag_ids': selectedTags.map((tag) => tag.id).toList()..sort(),
      'driver_id': choice(driverController, driverId),
      'future_driver_id': choice(futureDriverController, futureDriverId),
      'manager_id': choice(fleetManagerController, fleetManagerId),
      'next_assignation_date': text(assignedDateController),
      'order_date': text(orderDateController),
      'acquisition_date': text(registrationDateController),
      'write_off_date': text(cancellationDateController),
      _contractDateField: text(firstContractDateController),
      'vin_sn': text(chassisNumberController),
      'location': text(locationController),
      'odometer': number(lastOdometerController),
      'horsepower_tax': number(horsePowerTaxationController),
      'car_value': number(catalogValueController),
      'net_car_value': number(purchaseValueController),
      'residual_value': number(residualValueController),
      'model_year': text(modelYearController),
      'seats': number(modelSeatingCapacityController),
      'doors': number(modelNoOfDoorsController),
      'color': text(modelColorController),
      'trailer_hook': _isChecked,
      'fuel_type': choice(engineFuelTypeController, selectedFuelTypeKey),
      'transmission': choice(
        engineTransmissionController,
        selectedTransmissionTypeKey,
      ),
      'power': number(enginePowerController),
      'vehicle_range': number(engineRangeController),
      'co2': number(engineC02EmissionController),
      'co2_standard': text(engineEmissionStandardController),
      'description': notes.isEmpty ? false : textToNotes(notes),

      /// Only the flag of the vehicle's own type: up to Odoo 18 they belong to
      /// the driver, who may have a car and a bike. Odoo 20 has a single one.
      /// The save leaves out the names this database does not have.
      if (isCar) ...{
        'plan_to_change_car': _planToChangeCar,
        'plan_to_change_vehicle': _planToChangeCar,
      },
      if (isBike) ...{
        'plan_to_change_bike': _planToChangeBike,
        'plan_to_change_vehicle': _planToChangeBike,
        'frame_type': choice(bikeFrameTypeController, selectedBikeFrameTypeKey),
        'frame_size': number(bikeFrameSizeController),
        'electric_assistance': _hasElectricAssistance,
      },
    };
  }

  /// What the user changed since the form was filled or, on a new vehicle,
  /// filled in.
  Map<String, dynamic> _changes() {
    bool same(dynamic a, dynamic b) =>
        a is List && b is List ? listEquals(a, b) : a == b;
    return {
      for (final entry in _formValues().entries)
        if (!same(entry.value, _loadedValues[entry.key] ?? false))
          entry.key: entry.value,
    };
  }

  /// Whether the form was filled from the vehicle [id].
  bool isVehicleLoaded(int id) => _loadedVehicleId == id;

  /// Whether the form holds something Odoo does not have yet.
  bool get hasUnsavedChanges =>
      _changes().isNotEmpty || _unchosenPicker() != null;

  /// The first picker with text in it that is not its choice, or null.
  String? _unchosenPicker() {
    final pickers = {
      'model': vehicleController,
      'driver': driverController,
      'future driver': futureDriverController,
      'category': categoryController,
      'fleet manager': fleetManagerController,
      'fuel type': engineFuelTypeController,
      'transmission type': engineTransmissionController,
      'bike frame type': bikeFrameTypeController,

      /// A year typed in full needs no choosing.
      if (!yearsList.contains(int.tryParse(modelYearController.text.trim())))
        'model year': modelYearController,
    };
    for (final MapEntry(key: label, value: controller) in pickers.entries) {
      final text = controller.text.trim();
      if (text.isNotEmpty && text != _chosenText[controller]) return label;
    }
    return null;
  }

  /// Why the form can't be saved as it is, or null.
  String? _formProblem() {
    final picker = _unchosenPicker();
    if (picker != null) {
      return 'Choose the $picker from the list, or empty the field.';
    }

    final numbers = {
      'Last Odometer': lastOdometerController,
      if (supportsHorsepowerTax)
        'Horse Power Taxation': horsePowerTaxationController,
      'Catalog Value': catalogValueController,
      'Purchase Value': purchaseValueController,
      'Residual Value': residualValueController,
      'Seating Capacity': modelSeatingCapacityController,
      'Number of Doors': modelNoOfDoorsController,
      'Power': enginePowerController,
      'Range': engineRangeController,
      'CO₂ Emissions': engineC02EmissionController,
      'Frame Size': bikeFrameSizeController,
    };
    for (final MapEntry(key: label, value: controller) in numbers.entries) {
      final text = controller.text.trim();
      if (text.isNotEmpty && num.tryParse(text) == null) {
        return '$label must be a number.';
      }
    }

    /// Odoo keeps the last reading whatever is sent for an empty one.
    final reading = _loadedValues['odometer'];
    if (lastOdometerController.text.trim().isEmpty &&
        reading is num &&
        reading > 0) {
      return 'Enter the last odometer: Odoo can\'t remove a reading here.';
    }
    return null;
  }

  /// Loads the vehicle [id] into the form and the details page.
  ///
  /// The form is emptied first: until this vehicle's own values are in, there
  /// is nothing of another one to see or to save.
  Future<void> fetchVehicleDetails(int id) async {
    final request = ++_detailsRequest;
    _resetForm();
    vehicleId = id;
    isVehicleDetailsLoading = true;
    notifyListeners();
    try {
      final odooClient = OdooSessionManager.callKwWithCompany;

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
        'image_256',
        'image_128',

        /// Renamed across series rather than added: newest spelling first,
        /// and the database picks the one it has.
        ..._contractDateFieldCandidates,
      ];

      final List<String> fields = await OdooFieldSupport.filterFields(
        'fleet.vehicle',
        requestedFields,
      );

      final List<dynamic> response = await odooClient({
        'model': 'fleet.vehicle',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['id', '=', id],

            /// Without this Odoo leaves out an archived vehicle.
            [
              'active',
              'in',
              [true, false],
            ],
          ],
          'fields': fields,
        },
      });
      if (request != _detailsRequest) return;

      final details = ModelFleetVehicleDetails.fromJson(response);
      if (details.records.isEmpty) {
        modelFleetVehicleDetails = details;
        return;
      }

      final vehicle = details.records.first;
      final tags = await _readTags(vehicle.tagIds);
      if (normalizeVehicleType(vehicle.vehicleType) == 'bike') {
        await loadBikeFrameTypes();
      }
      if (request != _detailsRequest) return;

      final record = response.first as Map;
      supportsVehicleRange = record.containsKey('vehicle_range');
      supportsHorsepowerTax = record.containsKey('horsepower_tax');
      supportsOrderDate = record.containsKey('order_date');
      _contractDateField = _contractDateFieldCandidates.firstWhere(
        record.containsKey,
        orElse: () => _contractDateField,
      );
      modelFleetVehicleDetails = details;
      vehicleImageBytes = _decodeOdooImage(record);
      vehicleTags = tags;
      selectedTags = tags
          .map((t) => FleetTagItem(id: t.id, name: t.name, color: t.color))
          .toList();
      tagsController.text = selectedTags.map((e) => e.name).join(", ");
      _fillForm(vehicle);
      _loadedValues = _formValues();
      _loadedVehicleId = id;
    } on AccountChangedException {
      // The answer belongs to the account the user has left.
    } catch (e) {
      if (request == _detailsRequest) detailsError = OdooErrorText.message(e);
    } finally {
      if (request == _detailsRequest) {
        isVehicleDetailsLoading = false;
        notifyListeners();
      }
    }
  }

  /// The names and colours of the tags [ids], in that order.
  Future<List<TagItem>> _readTags(List<int> ids) async {
    if (ids.isEmpty) return [];
    final List<dynamic> rows = await OdooSessionManager.callKwWithCompany({
      'model': 'fleet.vehicle.tag',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['id', 'in', ids],
        ],
        'fields': ['id', 'name', 'color'],
      },
    });
    final byId = {
      for (final row in rows)
        row['id'] as int: TagItem(
          id: row['id'] as int,
          name: safeString(row['name']),
          color: row['color'] is int ? row['color'] as int : 0,
        ),
    };
    return ids.map((id) => byId[id]).nonNulls.toList();
  }

  String normalizeVehicleType(String? type) {
    if (type == null) return '';
    final t = type.toLowerCase().trim();
    if (t.contains('bike') || t.contains('motor')) return 'bike';
    if (t.contains('car')) return 'car';
    return '';
  }

  /// Shows the tab [index]. What was typed in the others stays.
  void setSelectedVehicleDetailsLog(int index) {
    selectedVehicleDetailsIndex = index;
    closeAllDropdowns();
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
  String _describeSaveError(Object e) => OdooErrorText.message(e);

  /// Id of the vehicle the last successful [addNewVehicleDetails] created, so
  /// the page can attach files picked before it existed.
  int? createdVehicleId;

  /// Creates the vehicle from what the user filled in. The rest is left out, so
  /// Odoo takes it from the vehicle's model or uses its own default.
  Future<bool> addNewVehicleDetails() async {
    if (isVehiclesDetailsUpdating) return false;
    if (!validateVehicleModel()) return false;
    saveErrorMessage = _formProblem();
    if (saveErrorMessage != null) return false;

    try {
      isVehiclesDetailsUpdating = true;
      notifyListeners();
      _contractDateField = await _resolveContractDateField();

      final dynamic created = await _send('create', [], _changes());
      final int newVehicleId = created is List
          ? created.first as int
          : created as int;
      if (newVehicleId <= 0) return false;
      createdVehicleId = newVehicleId;
      return true;
    } catch (e) {
      saveErrorMessage = _describeSaveError(e);
      return false;
    } finally {
      /// Every way out has to clear this, or a failed create leaves the Save
      /// button disabled.
      isVehiclesDetailsUpdating = false;
      notifyListeners();
    }
  }

  Future<String> _resolveContractDateField() async {
    final available = await OdooFieldSupport.firstAvailable(
      'fleet.vehicle',
      _contractDateFieldCandidates,
    );
    if (available != null) return available;
    final major = await OdooSessionManager.getServerMajorVersion();
    return major >= 19 ? 'contract_date_start' : 'first_contract_date';
  }

  /// Creates or writes a vehicle with the form's [changes].
  ///
  /// Odoo refuses a save in full over one field it does not have, such as
  /// `vehicle_range` on Odoo 17, so those are left out.
  Future<dynamic> _send(
    String method,
    List<dynamic> ids,
    Map<String, dynamic> changes,
  ) async {
    final values = await _withModelSpecs(changes);
    final tagIds = values['tag_ids'];
    if (tagIds is List) {
      values['tag_ids'] = [
        [6, 0, tagIds],
      ];
    }
    final supported = await OdooFieldSupport.pruneValues(
      'fleet.vehicle',
      values,
    );
    return OdooFieldSupport.callDroppingInvalidFields<dynamic>(
      supported,
      (payload) => OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle',
        'method': method,
        'args': [...ids, payload],
        'kwargs': {},
      }),
    );
  }

  /// What a vehicle takes over from its model, as Odoo 16 to 18 do it: the
  /// model's field and the vehicle's.
  static const Map<String, String> _modelSpecs = {
    'transmission': 'transmission',
    'model_year': 'model_year',
    'electric_assistance': 'electric_assistance',
    'color': 'color',
    'seats': 'seats',
    'doors': 'doors',
    'trailer_hook': 'trailer_hook',
    'default_co2': 'co2',
    'co2_standard': 'co2_standard',
    'default_fuel_type': 'fuel_type',
    'power': 'power',
    'horsepower': 'horsepower',
    'horsepower_tax': 'horsepower_tax',
    'category_id': 'category_id',
    'vehicle_range': 'vehicle_range',
    'power_unit': 'power_unit',
  };

  /// [changes], with the new model's own specs next to the ones the user set.
  ///
  /// Up to Odoo 18 one calculation fills all of them from the model, and
  /// sending a single spec turns it off for the others too: a new vehicle with
  /// only a colour would get no seats, doors or fuel type.
  Future<Map<String, dynamic>> _withModelSpecs(
    Map<String, dynamic> changes,
  ) async {
    final modelId = changes['model_id'];
    if (modelId is! int || !_modelSpecs.values.any(changes.containsKey)) {
      return {...changes};
    }
    if (await OdooSessionManager.getServerMajorVersion() >= 19) {
      return {...changes};
    }

    final List<dynamic> rows = await OdooSessionManager.callKwWithCompany({
      'model': 'fleet.vehicle.model',
      'method': 'read',
      'args': [
        [modelId],
      ],
      'kwargs': {
        'fields': await OdooFieldSupport.filterFields(
          'fleet.vehicle.model',
          _modelSpecs.keys.toList(),
        ),
      },
    });
    final Map<dynamic, dynamic> model = rows.isEmpty
        ? const {}
        : rows.first as Map;

    dynamic stored(String field) {
      final value = model[field];
      if (value is List) return value.isEmpty ? null : value.first;

      /// The year is a number on the model and text on the vehicle.
      if (field == 'model_year' && value is int) {
        return value == 0 ? null : '$value';
      }
      return value == false || value == 0 || value == '' ? null : value;
    }

    return {
      for (final MapEntry(key: field, value: target) in _modelSpecs.entries)
        if (stored(field) != null) target: stored(field),
      ...changes,
    };
  }

  String displayValue(String? value) {
    if (value == null) return "-";
    if (value.trim().isEmpty) return "-";
    if (value.toLowerCase() == 'null') return "-";
    return value;
  }

  /// Writes what the user changed to the vehicle the form was filled from.
  Future<bool> updateVehicleDetails() async {
    if (isVehiclesDetailsUpdating) return false;
    if (!validateVehicleModel()) return false;

    final id = _loadedVehicleId;
    if (id == null || id != vehicleId) {
      saveErrorMessage =
          'This vehicle is not loaded. Go back and open it again.';
      return false;
    }
    saveErrorMessage = _formProblem();
    if (saveErrorMessage != null) return false;
    final changes = _changes();
    if (changes.isEmpty) return true;

    try {
      isVehiclesDetailsUpdating = true;
      notifyListeners();

      final dynamic updated = await _send('write', [
        [id],
      ], changes);
      if (updated != true) return false;

      /// Odoo has these now, so another save must not send them again: every
      /// odometer value it gets becomes a new log.
      if (_loadedVehicleId == id) {
        _loadedValues = {..._loadedValues, ...changes};
      }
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

  void toggleYearDropdown() {
    showYearDropdown = !showYearDropdown;
    if (showYearDropdown) filteredYears = List<int>.of(yearsList);
    notifyListeners();
  }

  void filterYears(String query) {
    if (query.isEmpty) {
      filteredYears = List<int>.of(yearsList);
    } else {
      filteredYears = yearsList
          .where((year) => year.toString().contains(query.trim()))
          .toList();
    }
    notifyListeners();
  }

  void selectYear(int year) {
    _choose(modelYearController, year.toString());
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
      _showFuelTypeLabel();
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

  Future<void> toggleFuelTypeDropdown() async {
    showFuelTypeDropdown = !showFuelTypeDropdown;
    notifyListeners();
    if (showFuelTypeDropdown && fuelTypes.isEmpty) await loadFuelTypes();
  }

  void selectFuelType(FuelTypeSelectionItem item) {
    _choose(engineFuelTypeController, item.label);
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
      _showTransmissionLabel();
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
    _choose(engineTransmissionController, item.label);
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

  void clearOnLogout() {
    selectedVehicleDetailsIndex = 0;

    /// Answers still on their way belong to the previous account.
    _detailsRequest++;
    _tagsRequestId++;
    _tagsSearchDebounce?.cancel();
    for (final search in [
      _vehicleRemote,
      _categoryRemote,
      _driverRemote,
      _futureDriverRemote,
      _fleetManagerRemote,
    ]) {
      search.cancelPending();
      search.begin();
    }

    _resetForm();

    modelFleetVehicleTags = null;
    vehicleCategories = [];
    modelVehicleState = null;
    modelFetchFleetManager = null;

    bikeFrameTypes = [];
    filteredBikeFrameTypes = [];
    fuelTypes = [];
    filteredFuelTypes = [];
    transmissionTypes = [];
    filteredTransmissionTypes = [];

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
    isVehicleCategoryLoading = false;
    isVehicleStateLoading = false;
    isVehicleStateUpdating = false;
    isVehiclesDetailsUpdating = false;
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
