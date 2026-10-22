import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_submit_button.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/designs/widget_snackbar.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/core/utils/responsive_utils.dart';
import 'package:mobo_projects/core/utils/safe_image_bytes.dart';
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';

import 'package:mobo_projects/models/model_fetch_fleet_manager.dart';
import 'package:mobo_projects/models/model_fetch_vehicle_category.dart';
import 'package:mobo_projects/features/dashboard/dashboard_provider.dart';
import 'package:mobo_projects/features/vehicles/vehicles_provider.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:mobo_projects/shared/services/review_service.dart';
import 'package:provider/provider.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart'
    as Driverfetch;
import '../../models/model_vehicles_list.dart';
import 'package:mobo_projects/shared/widgets/forms/field_label.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_bool_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_date_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_multi_select_field.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_tags.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_select_field.dart';
import 'package:mobo_projects/shared/widgets/dialogs/quick_create_tag_dialog.dart';
import 'package:mobo_projects/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_projects/shared/widgets/dialogs/confirm_discard_dialog.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';
import 'package:mobo_projects/shared/widgets/attachments/attachments_section.dart';
import 'vehicle_info_tab_content.dart';

class EditVehiclesDetailsPage extends StatefulWidget {
  final int vehicleId;

  EditVehiclesDetailsPage({super.key, required this.vehicleId});

  @override
  State<EditVehiclesDetailsPage> createState() =>
      _EditVehiclesDetailsPageState();
}

class _EditVehiclesDetailsPageState extends State<EditVehiclesDetailsPage> {
  bool get isEditMode => widget.vehicleId > 0;

  /// `provider.isVehiclesDetailsUpdating` only spans the odoo write() call.
  /// This spans the whole tap-to-navigate flow (write + list/dashboard
  /// refresh + pop) so the button can't be tapped again while that's in
  /// flight and the loading state stays visible until the screen actually
  /// moves on.
  bool _isSubmitting = false;

  /// Files picked on the create form, uploaded once the vehicle has an id.
  final PendingAttachments _pendingAttachments = PendingAttachments();

  @override
  void dispose() {
    _pendingAttachments.dispose();
    super.dispose();
  }

  /// Snapshot of every controller's text + the non-controller-backed
  /// selections, taken once edit mode's `fetchVehicleDetails` has actually
  /// populated the form (see [_captureInitialSnapshot]). `_hasUnsavedChanges`
  /// diffs the provider's live state against this to decide whether a
  /// "Discard Changes?" prompt is warranted on back navigation.
  final Map<TextEditingController, String> _initialControllerText = {};
  List<int> _initialTagIds = [];
  bool _initialIsCarAvailable = false;
  int? _initialDriverId;
  int? _initialFutureDriverId;
  int? _initialFleetManagerId;
  int? _initialVehicleModelId;
  int? _initialCategoryId;
  String? _initialFuelTypeKey;
  String? _initialTransmissionTypeKey;
  String? _initialBikeFrameTypeKey;
  bool _initialTrailerHitched = false;
  bool _initialPlanToChangeCar = false;
  bool _initialPlanToChangeBike = false;
  bool _initialHasElectricAssistance = false;

  /// Guards against diffing before [_captureInitialSnapshot] has run (e.g. if
  /// `fetchVehicleDetails` hasn't resolved yet) — without this, comparing
  /// against an empty snapshot would make every loaded field look "changed".
  bool _hasCapturedSnapshot = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<VehiclesDetailsProvider>();

      /// The provider is shared with the details screen, which may have left
      /// a different tab selected.
      provider.setSelectedVehicleDetailsLog(0);

      /// Options for the Model tab's fuel / transmission pickers (also loads
      /// transmission types).
      provider.loadFuelTypes();
      provider.resolveFieldSupport();

      if (isEditMode) {
        await provider.fetchVehicleDetails(widget.vehicleId);
        if (!mounted) return;

        /// Odoo stores notes as HTML; the editor is plain text.
        provider.vehicleDetailsNotes.text = provider.stripHtmlTags(
          provider.vehicleDetailsNotes.text,
        );
        _captureInitialSnapshot(provider);
      } else {
        provider.initializeAddVehicle();
        provider.fetchVehicleCategories();
      }
    });
  }

  /// Every controller this form can actually show the user, across both the
  /// car/bike detail sections rendered today and the extra fields the
  /// provider already keeps populated (tax/model/engine/notes) — kept as a
  /// list so the diff in `_hasUnsavedChanges` stays a simple loop instead of
  /// dozens of hand-written field comparisons.
  List<TextEditingController> _trackedControllers(
    VehiclesDetailsProvider provider,
  ) {
    return [
      provider.vehicleController,
      provider.categoryController,
      provider.fleetManagerController,
      provider.futureDriverController,
      provider.driverController,
      provider.licensePlateController,
      provider.chassisNumberController,
      provider.lastOdometerController,
      provider.locationController,
      provider.tagsController,
      provider.assignedDateController,
      provider.orderDateController,
      provider.registrationDateController,
      provider.cancellationDateController,
      provider.horsePowerTaxationController,
      provider.firstContractDateController,
      provider.catalogValueController,
      provider.purchaseValueController,
      provider.residualValueController,
      provider.modelYearController,
      provider.modelSeatingCapacityController,
      provider.modelNoOfDoorsController,
      provider.modelColorController,
      provider.engineFuelTypeController,
      provider.engineTransmissionController,
      provider.enginePowerController,
      provider.engineRangeController,
      provider.engineC02EmissionController,
      provider.engineEmissionStandardController,
      provider.bikeFrameTypeController,
      provider.bikeFrameSizeController,
      provider.vehicleDetailsNotes,
    ];
  }

  void _captureInitialSnapshot(VehiclesDetailsProvider provider) {
    _initialControllerText
      ..clear()
      ..addEntries(
        _trackedControllers(provider).map((c) => MapEntry(c, c.text)),
      );
    _initialTagIds = provider.selectedTags.map((t) => t.id).toList()..sort();
    _initialIsCarAvailable = provider.isCarAvailable;
    _initialDriverId = provider.selectedDriver?.id;
    _initialFutureDriverId = provider.selectedFutureDriver?.id;
    _initialFleetManagerId = provider.selectedFleetManager?.id;
    _initialVehicleModelId = provider.selectedVehicle?.id;
    _initialCategoryId = provider.vehicleCategoryItem?.id;
    _initialFuelTypeKey = provider.selectedFuelTypeKey;
    _initialTransmissionTypeKey = provider.selectedTransmissionTypeKey;
    _initialBikeFrameTypeKey = provider.selectedBikeFrameTypeKey;
    _initialTrailerHitched = provider.isChecked;
    _initialPlanToChangeCar = provider.planToChangeCar;
    _initialPlanToChangeBike = provider.planToChangeBike;
    _initialHasElectricAssistance = provider.hasElectricAssistance;
    _hasCapturedSnapshot = true;
  }

  bool _idListEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Parses a date controller's text (always `yyyy-MM-dd` — see
  /// [VehiclesDetailsProvider.chooseDate]/the `set*Date` setters) into a
  /// [DateTime] for [MoboDateField]'s `value`. Empty/unparseable text (e.g.
  /// a freshly-cleared field) safely becomes `null` instead of throwing.
  DateTime? _parseControllerDate(String text) {
    if (text.trim().isEmpty) return null;
    return DateTime.tryParse(text.trim());
  }

  /// Add mode: "any field populated" — mirrors a pure create-only form,
  /// since there's no prior state to diff against.
  /// Edit mode: a real before/after diff against the snapshot captured in
  /// [_captureInitialSnapshot] once `fetchVehicleDetails` loaded the record.
  bool _hasUnsavedChanges() {
    final provider = context.read<VehiclesDetailsProvider>();

    if (!isEditMode) {
      return provider.vehicleController.text.trim().isNotEmpty ||
          provider.licensePlateController.text.trim().isNotEmpty ||
          provider.categoryController.text.trim().isNotEmpty ||
          provider.driverController.text.trim().isNotEmpty ||
          provider.futureDriverController.text.trim().isNotEmpty ||
          provider.fleetManagerController.text.trim().isNotEmpty ||
          provider.locationController.text.trim().isNotEmpty ||
          provider.chassisNumberController.text.trim().isNotEmpty ||
          provider.lastOdometerController.text.trim().isNotEmpty ||
          provider.assignedDateController.text.trim().isNotEmpty ||
          provider.orderDateController.text.trim().isNotEmpty ||
          provider.registrationDateController.text.trim().isNotEmpty ||
          provider.cancellationDateController.text.trim().isNotEmpty ||
          provider.selectedTags.isNotEmpty ||
          provider.vehicleDetailsNotes.text.trim().isNotEmpty ||
          provider.horsePowerTaxationController.text.trim().isNotEmpty ||
          provider.catalogValueController.text.trim().isNotEmpty ||
          provider.purchaseValueController.text.trim().isNotEmpty ||
          provider.residualValueController.text.trim().isNotEmpty ||
          _pendingAttachments.items.isNotEmpty;
    }

    /// `fetchVehicleDetails` hasn't resolved (or the record failed to load)
    /// yet — nothing to compare against, so there's nothing to lose.
    if (!_hasCapturedSnapshot) return false;

    for (final entry in _initialControllerText.entries) {
      if (entry.key.text != entry.value) return true;
    }

    final currentTagIds = provider.selectedTags.map((t) => t.id).toList()
      ..sort();
    if (!_idListEquals(currentTagIds, _initialTagIds)) return true;

    if (provider.isCarAvailable != _initialIsCarAvailable) return true;
    if (provider.selectedDriver?.id != _initialDriverId) return true;
    if (provider.selectedFutureDriver?.id != _initialFutureDriverId) {
      return true;
    }
    if (provider.selectedFleetManager?.id != _initialFleetManagerId) {
      return true;
    }
    if (provider.selectedVehicle?.id != _initialVehicleModelId) return true;
    if (provider.vehicleCategoryItem?.id != _initialCategoryId) return true;
    if (provider.selectedFuelTypeKey != _initialFuelTypeKey) return true;
    if (provider.selectedTransmissionTypeKey != _initialTransmissionTypeKey) {
      return true;
    }
    if (provider.selectedBikeFrameTypeKey != _initialBikeFrameTypeKey) {
      return true;
    }
    if (provider.isChecked != _initialTrailerHitched) return true;
    if (provider.planToChangeCar != _initialPlanToChangeCar) return true;
    if (provider.planToChangeBike != _initialPlanToChangeBike) return true;
    if (provider.hasElectricAssistance != _initialHasElectricAssistance) {
      return true;
    }

    return false;
  }

  Future<bool> _showUnsavedChangesDialog() async {
    final result = await ConfirmDiscardDialog.show(
      context,
      title: 'Discard Changes?',
      message:
          'You have unsaved changes that will be lost if you leave this page. Are you sure you want to discard these changes?',
      discardLabel: 'Discard',
      cancelLabel: 'Stay',
    );
    return result ?? false;
  }

  Future<void> _handleBack() async {
    if (!_hasUnsavedChanges()) {
      Navigator.pop(context);
      return;
    }
    final discard = await _showUnsavedChangesDialog();
    if (discard && mounted) {
      Navigator.pop(context);
    }
  }

  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return Consumer<VehiclesDetailsProvider>(
      builder: (context, provider, child) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _handleBack();
          },

          /// Tapping empty space doesn't unfocus a text field by default in
          /// Flutter — without this, a `MoboSearchSelectField`/typeahead
          /// field left focused (and its suggestions list open) stays that
          /// way until something else explicitly takes focus, since nothing
          /// about tapping a bare background is inherently "a focus change."
          child: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: Scaffold(
              appBar: AppBar(
                leadingWidth: 50,
                surfaceTintColor: Colors.transparent,
                backgroundColor: Colors.transparent,
                elevation: 0,
                automaticallyImplyLeading: false,
                leading: SizedBox(
                  height: 36,
                  width: 36,
                  child: Center(
                    child: buildIcon(
                      icon: HugeIcons.strokeRoundedArrowLeft01,
                      color: isDarkTheme
                          ? AllDesigns.whiteColor
                          : AllDesigns.blackColor,
                      size: 25,
                      onTap: () => _handleBack(),
                    ),
                  ),
                ),

                title: Text(
                  isEditMode ? "Edit Vehicles Details" : "Add Vehicle",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: isDarkTheme
                        ? AllDesigns.whiteColor
                        : AllDesigns.blackColor,
                  ),
                ),
              ),
              body: SingleChildScrollView(
                key: const Key('test_case_singleChildScroll_key'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: ResponsiveUtils.constrainedContent(
                  context,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 10),
                      vehicleInfoCard(
                        title: "Vehicle Information",
                        isDarkTheme: isDarkTheme,
                        children: [
                          MoboSearchSelectField<VehicleModelItem>(
                            subText: "Model",
                            // §6 — provider.validateVehicleModel() enforces this
                            isRequired: true,
                            leadingIcon: HugeIcons.strokeRoundedCar05,
                            controller: provider.vehicleController,
                            hintText: "Select Model",
                            dropdownIcon: provider.showVehicleList
                                ? HugeIcons.strokeRoundedArrowUp01
                                : HugeIcons.strokeRoundedArrowDown01,
                            showDropdown: provider.showVehicleList,
                            isLoading: provider.isVehicleLoading,
                            items: provider.filteredVehicles,
                            onFieldTap: () =>
                                provider.toggleVehicleList(context),
                            onSearch: provider.updateVehicleSearch,
                            onItemTap: provider.selectVehicle,
                            isItemSelected: (v) =>
                                provider.selectedVehicle?.id == v.id,
                            titleBuilder: (v) => v.name,
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),
                          _widgetVehiclesTextFormFieldWidget(
                            maxLines: 1,
                            provider: provider,
                            "License Plate",
                            controller: provider.licensePlateController,
                            icon: HugeIcons.strokeRoundedIdentityCard,
                            hintText: "Enter license plate number",
                            inputFormatters: [],
                            keyboardType: TextInputType.text,
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),
                          buildEditTagsCard(
                            provider: provider,
                            isDarkTheme: isDarkTheme,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      vehicleInfoCard(
                        isDarkTheme: isDarkTheme,
                        title: "Driver Information",
                        children: [
                          MoboSearchSelectField<Driverfetch.Record>(
                            subText: "Driver",
                            leadingIcon: HugeIcons.strokeRoundedUser,
                            controller: provider.driverController,
                            hintText: "Select Driver",
                            dropdownIcon: provider.showDriverList
                                ? HugeIcons.strokeRoundedArrowUp01
                                : HugeIcons.strokeRoundedArrowDown01,
                            showDropdown: provider.showDriverList,
                            isLoading: provider.isDriverLoading,
                            items: provider.filteredDrivers,
                            onFieldTap: provider.toggleDriverList,
                            onSearch: provider.updateDriverSearch,
                            onItemTap: provider.selectDriver,
                            isItemSelected: (d) =>
                                provider.selectedDriver?.id == d.id,
                            titleBuilder: (d) => d.completeName ?? "Unknown",
                            leadingBuilder: (d) => _buildDriverAvatar(d),
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),
                          MoboSearchSelectField<Driverfetch.Record>(
                            subText: "Future Driver",
                            leadingIcon: HugeIcons.strokeRoundedUser,
                            controller: provider.futureDriverController,
                            hintText: "Select Future Driver ",
                            dropdownIcon: provider.showFutureDriverList
                                ? HugeIcons.strokeRoundedArrowUp01
                                : HugeIcons.strokeRoundedArrowDown01,
                            showDropdown: provider.showFutureDriverList,
                            isLoading: provider.isFutureDriverLoading,
                            items: provider.filteredFutureDrivers,
                            onFieldTap: provider.toggleFutureDriverList,
                            onSearch: provider.updateFutureDriverSearch,
                            onItemTap: provider.selectFutureDriver,
                            isItemSelected: (d) =>
                                provider.selectedFutureDriver?.id == d.id,
                            titleBuilder: (d) => d.completeName ?? "Unknown",
                            leadingBuilder: (d) => _buildDriverAvatar(d),
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),

                          if (provider.isCar)
                            MoboBoolField(
                              label: "Plan to Change Car",
                              value: provider.planToChangeCar,
                              onChanged: (v) => provider.setPlanToChangeCar(v),
                            ),

                          if (provider.isBike)
                            MoboBoolField(
                              label: "Plan to Change Bike",
                              value: provider.planToChangeBike,
                              onChanged: (v) => provider.setPlanToChangeBike(v),
                            ),

                          const SizedBox(height: 10),
                          MoboDateField(
                            label: "Assignment Date",
                            hintText: "Choose Assignment Date",
                            isDark: isDarkTheme,
                            value: _parseControllerDate(
                              provider.assignedDateController.text,
                            ),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                            onChanged: provider.setAssignedDate,
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),
                      vehicleInfoCard(
                        isDarkTheme: isDarkTheme,

                        title: "Vehicle",
                        children: [
                          MoboSearchSelectField<VehicleCategoryItem>(
                            subText: "Category",
                            leadingIcon: HugeIcons.strokeRoundedCar04,
                            controller: provider.categoryController,
                            hintText: "Select Category",
                            dropdownIcon: provider.showVehicleCategoryList
                                ? HugeIcons.strokeRoundedArrowUp01
                                : HugeIcons.strokeRoundedArrowDown01,
                            showDropdown: provider.showVehicleCategoryList,
                            isLoading: provider.isVehicleCategoryLoading,
                            items: provider.filteredCategory,
                            onFieldTap: provider.toggleVehicleCategoryList,
                            onSearch: provider.updateVehicleCategorySearch,
                            onItemTap: provider.selectVehicleCategory,
                            isItemSelected: (c) =>
                                provider.categoryController.text == c.name,
                            titleBuilder: (c) => c.name,
                            isDarkTheme: isDarkTheme,
                            createNewLabel: "Create new category",
                            onCreateNew: () async {
                              final name = await CommonDialog.prompt(
                                context,
                                title: "New Category",
                                placeholder: "Category name",
                                confirmText: "Create",
                              );
                              if (name == null || name.isEmpty) return;
                              final success = await provider
                                  .createAndSelectVehicleCategory(name);
                              if (!success && mounted) {
                                CustomSnackbar.showError(
                                  context,
                                  "Failed to create category",
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          MoboDateField(
                            label: "Order Date",
                            hintText: "Choose Order Date",
                            isDark: isDarkTheme,
                            value: _parseControllerDate(
                              provider.orderDateController.text,
                            ),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                            onChanged: provider.setOrderDate,
                          ),

                          const SizedBox(height: 10),
                          MoboDateField(
                            label: "Registration Date",
                            hintText: "Choose Registration Date",
                            isDark: isDarkTheme,
                            value: _parseControllerDate(
                              provider.registrationDateController.text,
                            ),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                            onChanged: provider.setRegistrationDate,
                          ),
                          const SizedBox(height: 10),
                          MoboDateField(
                            label: "Cancellation Date",
                            hintText: "Choose Cancellation Date",
                            isDark: isDarkTheme,
                            value: _parseControllerDate(
                              provider.cancellationDateController.text,
                            ),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                            onChanged: provider.setCancellationDate,
                          ),
                          const SizedBox(height: 10),
                          _widgetVehiclesTextFormFieldWidget(
                            maxLines: 1,
                            provider: provider,
                            "Chassis Number",
                            controller: provider.chassisNumberController,
                            icon: HugeIcons.strokeRoundedIdentityCard,
                            hintText: "Enter the Chassis number",
                            inputFormatters: [],
                            keyboardType: TextInputType.text,
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),
                          _widgetVehiclesTextFormFieldWidget(
                            maxLines: 1,
                            provider: provider,
                            "Last Odometer",
                            controller: provider.lastOdometerController,
                            icon: HugeIcons.strokeRoundedDashboardSpeed01,
                            hintText: "Enter the Last Odometer run",
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            keyboardType: TextInputType.number,
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),
                          MoboSearchSelectField<UserRecord>(
                            isDarkTheme: isDarkTheme,
                            subText: "Fleet Manager",
                            leadingIcon: HugeIcons.strokeRoundedUser,
                            controller: provider.fleetManagerController,
                            hintText: "Select Fleet Manager",
                            dropdownIcon: provider.showFleetManagerList
                                ? HugeIcons.strokeRoundedArrowUp01
                                : HugeIcons.strokeRoundedArrowDown01,
                            showDropdown: provider.showFleetManagerList,
                            isLoading: provider.isFleetManagerLoading,
                            items: provider.filteredFleetManagers,
                            onFieldTap: provider.toggleFleetManagerList,
                            onSearch: provider.updateFleetManagerSearch,
                            onItemTap: (UserRecord user) {
                              provider.selectFleetManager(user);
                            },
                            isItemSelected: (UserRecord user) =>
                                provider.selectedFleetManager?.id == user.id,
                            titleBuilder: (UserRecord user) => user.name,
                          ),
                          const SizedBox(height: 10),
                          _widgetVehiclesTextFormFieldWidget(
                            maxLines: 1,
                            provider: provider,
                            "Location",
                            controller: provider.locationController,
                            icon: HugeIcons.strokeRoundedLocation04,
                            hintText: "Enter the location",
                            inputFormatters: [],
                            keyboardType: TextInputType.text,
                            isDarkTheme: isDarkTheme,
                          ),
                          MoboBoolField(
                            label: "Make Vehicle Available",
                            value: provider.isCarAvailable,
                            onChanged: (v) =>
                                provider.vehicleAvailabilityToggle(v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      VehicleInfoTabBar(isDarkTheme: isDarkTheme),
                      const SizedBox(height: 12),
                      if (provider.selectedVehicleDetailsIndex == 3)
                        VehicleInfoTabContent(
                          index: 3,
                          editable: true,
                          isDarkTheme: isDarkTheme,
                          vehicleId: widget.vehicleId,
                          pending: _pendingAttachments,
                        )
                      else
                        MoboCard(
                          margin: EdgeInsets.zero,
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: VehicleInfoTabContent(
                            index: provider.selectedVehicleDetailsIndex,
                            editable: true,
                            isDarkTheme: isDarkTheme,
                            vehicleId: widget.vehicleId,
                          ),
                        ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),

              /// Pinned to the bottom of the viewport instead of scrolling with
              /// the form content, so it stays reachable without scrolling all
              /// the way down — same placement as the reference app's sticky
              /// save button (`bottomNavigationBar`, not inline form content).
              bottomNavigationBar: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  10,
                  16,
                  MediaQuery.of(context).padding.bottom + 12,
                ),

                /// Listens to `vehicleController` directly rather than relying
                /// solely on the surrounding `Consumer` to repaint this button
                /// whenever the provider happens to call `notifyListeners()`.
                /// Selecting a vehicle from the "Model" field above does call
                /// it, but routing the button's own ready-state straight off
                /// the controller's `ValueListenable` means it can never fall
                /// out of sync with what the field is actually showing — it
                /// reflects the field's own text the instant it changes, same
                /// as any other form validation keyed off a controller.
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: provider.vehicleController,
                  builder: (context, vehicleValue, _) {
                    return MoboSubmitButton(
                      key: const Key("add_edit_vehicle_key"),
                      label: isEditMode ? "Update" : "Add Vehicle",
                      loadingLabel: isEditMode
                          ? "Vehicle Updating"
                          : "Vehicle Adding",
                      isLoading:
                          provider.isVehiclesDetailsUpdating || _isSubmitting,
                      isReady:
                          isEditMode || vehicleValue.text.trim().isNotEmpty,
                      onPressed: () async {
                        if (!provider.validateVehicleModel()) {
                          CustomSnackbar.showError(
                            context,
                            "Please fill required fields",
                          );
                          return;
                        }

                        final dashboardProvider = context
                            .read<DashboardProvider>();
                        final vehiclesProvider = context
                            .read<VehiclesProvider>();

                        setState(() => _isSubmitting = true);
                        try {
                          bool success;

                          if (isEditMode) {
                            success = await provider.updateVehicleDetails();
                          } else {
                            success = await provider.addNewVehicleDetails();
                          }

                          if (!mounted) return;
                          var attachmentsFailed = 0;
                          final newId = provider.createdVehicleId;
                          if (success &&
                              !isEditMode &&
                              newId != null &&
                              _pendingAttachments.items.isNotEmpty) {
                            attachmentsFailed = await _pendingAttachments
                                .uploadAll(
                                  resModel: 'fleet.vehicle',
                                  resId: newId,
                                );
                          }
                          if (!mounted) return;
                          if (success) {
                            await vehiclesProvider.fetchVehicles(domain: []);
                            await dashboardProvider.refreshDashboard(context);

                            Navigator.of(context).pop();
                            await ReviewService().trackSignificantEvent();
                            if (attachmentsFailed > 0) {
                              CustomSnackbar.showError(
                                context,
                                "Vehicle added, but $attachmentsFailed attachment(s) failed to upload",
                              );
                            } else {
                              CustomSnackbar.showSuccess(
                                context,
                                isEditMode
                                    ? "Vehicle updated successfully"
                                    : "Vehicle added successfully",
                              );
                            }
                            provider.clearLoading();
                          } else {
                            final reason = provider.saveErrorMessage;
                            final action = isEditMode
                                ? "Vehicle update failed"
                                : "Vehicle adding failed";
                            CustomSnackbar.showError(
                              context,
                              reason == null ? action : "$action: $reason",
                            );
                          }
                          provider.closeAllDropdowns();
                        } finally {
                          if (mounted) setState(() => _isSubmitting = false);
                        }
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDriverAvatar(Driverfetch.Record driver) {
    Uint8List? imageBytes;

    if (driver.avatar128 != null && driver.avatar128!.isNotEmpty) {
      try {
        imageBytes = base64Decode(driver.avatar128!);
      } catch (_) {}
    }

    /// Guards against Odoo's `avatar_128` coming back as `false` (not simply
    /// absent) or a stale/truncated sync — both read as "non-null" here but
    /// aren't valid image data, which throws an uncaught "Invalid image
    /// data" exception on every frame if handed straight to `MemoryImage`.
    final safeBytes = safeImageBytes(imageBytes);

    return CircleAvatar(
      radius: 20,
      backgroundColor: AllDesigns.greyShade300Color,
      backgroundImage: safeBytes != null ? MemoryImage(safeBytes) : null,
      onBackgroundImageError: safeBytes != null ? (_, __) {} : null,
      child: safeBytes == null
          ? const Icon(Icons.person, color: Colors.black54)
          : null,
    );
  }

  Widget vehicleInfoCard({
    required String title,
    required List<Widget> children,
    required bool isDarkTheme,
  }) {
    return MoboCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: buildText(
              title,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.blackColor,
            ),
          ),

          Divider(
            color: isDarkTheme ? Colors.grey[700] : Colors.grey.shade200,
            endIndent: 10,
            indent: 10,
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget buildEditTagsCard({
    required VehiclesDetailsProvider provider,
    required bool isDarkTheme,
  }) {
    /// §7 — tags are a multi-select: primary pill chips in the closed field,
    /// and a searchable panel with square checkboxes when open.
    return MoboMultiSelectField<FleetTagItem>(
      label: "Tags",
      popupTitle: "Select Tags",
      hintText: "No tags selected",
      searchHintText: "Search...",
      selected: provider.selectedTags,
      options: provider.filteredTags,
      labelBuilder: (tag) => tag.name,
      isSelected: (tag) => provider.selectedTags.any((t) => t.id == tag.id),
      onToggle: provider.toggleTagSelection,
      onRemove: provider.toggleTagSelection,
      onTogglePanel: provider.toggleTagsList,
      isOpen: provider.showTagsList,
      isLoading: provider.isTagsLoading,
      onSearch: provider.updateTagsSearch,
      emptyText: "No tags found",
      createNewLabel: "Create new tag",
      onCreateNew: () async {
        final result = await showCreateTagDialog(context);
        if (result == null) return;
        final success = await provider.createAndSelectTag(
          result['name'] as String,
          result['color'] as int,
        );
        if (!success && mounted) {
          CustomSnackbar.showError(context, "Failed to create tag");
        }
      },
    );
  }

  Widget _widgetVehiclesTextFormFieldWidget(
    String? mainText, {
    required VehiclesDetailsProvider provider,
    required TextEditingController controller,
    List<List<dynamic>>? icon,
    required String? hintText,
    required List<TextInputFormatter>? inputFormatters,
    required TextInputType? keyboardType,
    required int? maxLines,
    required bool isDarkTheme,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          mainText.toString(),
          fontSize: 14,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade500Color,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          inputFormatters: inputFormatters,
          keyboardType: keyboardType,
          style: AppTheme.fieldValueStyle(isDarkTheme),
          decoration: InputDecoration(
            prefixIcon: icon == null
                ? null
                : buildIcon(
                    icon: icon,
                    color: isDarkTheme
                        ? AllDesigns.whiteColor
                        : AllDesigns.greyShade700Color,
                    size: 22,
                  ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 22,
              minHeight: 22,
            ),

            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 14,
              horizontal: 12,
            ),
            hintText: hintText,
            hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: const BorderSide(
                color: AppTheme.primaryColor,
                width: 2,
              ),
            ),
            filled: true,
            fillColor: AppTheme.inputFill(isDarkTheme),
          ),
        ),
      ],
    );
  }

  Widget buildText(
    String text, {
    double fontSize = 12,
    FontWeight fontWeight = FontWeight.normal,
    Color color = Colors.black,
    double letterSpacing = 0,
    TextAlign? textAlign,
    int? maxLines,
    TextOverflow? overflow,

    /// §6 — appends the red bold " *" required marker.
    bool isRequired = false,
  }) {
    return buildFieldLabel(
      text,
      isRequired: isRequired,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
      ),
    );
  }

  Widget buildTextData(
    String text,
    double fontsize, {
    FontWeight fontWeight = FontWeight.w400,
    required Color color,
  }) {
    return Text(
      text,
      style: TextStyle(
        fontSize: fontsize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: 0,
      ),
    );
  }

  Widget buildTextFormField({
    required TextEditingController controller,
    bool readOnly = false,
    int? maxLines,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? hintText,
  }) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      maxLines: maxLines,
      inputFormatters: inputFormatters,
      keyboardType: keyboardType,
      style: AppTheme.fieldValueStyle(isDarkTheme),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
        filled: true,
        fillColor: AppTheme.inputFill(isDarkTheme),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppTheme.primaryColor, width: 2),
        ),
      ),
    );
  }

  Widget buildIcon({
    required List<List<dynamic>> icon,
    required Color color,
    required double size,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(30),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: HugeIcon(icon: icon, size: size, color: color),
      ),
    );
  }
}
