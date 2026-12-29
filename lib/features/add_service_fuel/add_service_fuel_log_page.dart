import 'package:mobo_projects/shared/widgets/forms/submit_lock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_submit_button.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/models/model_vendors_list.dart';
import 'package:mobo_projects/models/model_add_log_drivers_list.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/add_service_fuel/add_service_fuel_log_provider.dart';
import 'package:mobo_projects/shared/services/review_service.dart';
import 'package:provider/provider.dart';
import 'dart:convert';

import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../shared/widgets/badges/odoo_status_bar.dart';
import '../../core/utils/responsive_utils.dart';
import 'package:mobo_projects/core/utils/safe_image_bytes.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/shared/widgets/forms/field_label.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_date_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_quantity_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_select_field.dart';
import 'package:mobo_projects/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_projects/shared/widgets/dialogs/confirm_discard_dialog.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';

/// Form for creating or editing a service or fuel log.
class AddServiceFuelLogPage extends StatefulWidget {
  /// 0 (default) = create a new log. A real id opens the form pre-filled
  /// for editing that record instead.
  final int logId;

  /// When set (create mode), this vehicle is pre-selected.
  final int? vehicleId;

  const AddServiceFuelLogPage({super.key, this.logId = 0, this.vehicleId});

  @override
  State<AddServiceFuelLogPage> createState() => _AddServiceFuelLogPageState();
}

class _AddServiceFuelLogPageState extends State<AddServiceFuelLogPage> {
  bool get isEditMode => widget.logId > 0;

  /// Spans the whole tap-to-navigate flow (write/create + activity-list
  /// refresh + pop), not just the provider's RPC-scoped `isSaveLoading`, so
  /// the button can't be double-tapped while any of that is in flight.
  bool _isSubmitting = false;

  /// Snapshot of every tracked controller's text as the form first settled
  /// (today's empty state for a new log, or the fetched record's values for
  /// an edit) — `_hasUnsavedChanges` diffs against this rather than just
  /// checking for non-empty text, since this page is shared by edit mode,
  /// where every field arrives pre-filled and a plain emptiness check would
  /// show the discard dialog on every single back-tap even with zero edits.
  final Map<TextEditingController, String> _initialValues = {};
  bool _hasCapturedSnapshot = false;

  List<TextEditingController> _trackedControllers(
    AddServiceFuelLogProvider provider,
  ) => [
    provider.descriptionController,
    provider.vehicleController,
    provider.serviceTypeController,
    provider.driverController,
    provider.dateController,
    provider.odometerController,
    provider.costController,
    provider.vendorController,
    provider.notesController,
  ];

  void _captureInitialSnapshot(AddServiceFuelLogProvider provider) {
    _initialValues
      ..clear()
      ..addEntries(
        _trackedControllers(
          provider,
        ).map((controller) => MapEntry(controller, controller.text)),
      );
    _hasCapturedSnapshot = true;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = Provider.of<AddServiceFuelLogProvider>(
        context,
        listen: false,
      );

      /// Start from a clean form: the provider is app-wide, and an answer for
      /// the log opened before may still be on its way.
      provider.resetFieldForm();
      provider.fetchVehiclesList();
      provider.fetchServiceList();
      provider.fetchVendorsList();
      provider.fetchDriversList();
      if (isEditMode) {
        provider.fetchServiceStateOptions();
        await _loadLog(provider);
        return;
      }
      if (widget.vehicleId != null) {
        await provider.prefillVehicle(widget.vehicleId!);
      }
      if (mounted) _captureInitialSnapshot(provider);
    });
  }

  /// Loads the log being edited, on opening and on Retry.
  Future<void> _loadLog(AddServiceFuelLogProvider provider) async {
    await provider.fetchServiceLogDetails(widget.logId);
    if (mounted) _captureInitialSnapshot(provider);
  }

  /// Moves the log to another stage, and says why when Odoo refuses it.
  Future<void> _changeState(
    AddServiceFuelLogProvider provider,
    String state,
  ) async {
    final success = await provider.updateServiceState(state);
    if (!mounted) return;
    if (success) {
      context.read<ActivityPageProvider>()
        ..fetchFuelLogActivity()
        ..fetchServiceActivityDetails();
      return;
    }
    final reason = provider.saveErrorMessage;
    if (reason == null) return;
    CustomSnackbar.showFailure(
      context,
      title: "Couldn't update the service status",
      message: reason,
    );
  }

  /// Parses `dateController`'s text (always `yyyy-MM-dd` — see
  /// [AddServiceFuelLogProvider.setSelectedDate]) into a [DateTime] for
  /// [MoboDateField]'s `value`. Empty/unparseable text safely becomes `null`
  /// instead of throwing.
  DateTime? _parseControllerDate(String text) {
    if (text.trim().isEmpty) return null;
    return DateTime.tryParse(text.trim());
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

  bool _hasUnsavedChanges() {
    if (!_hasCapturedSnapshot) return false;
    return _initialValues.entries.any((entry) => entry.key.text != entry.value);
  }

  Future<void> _handleBack() async {
    if (_isSubmitting) return;
    final provider = context.read<AddServiceFuelLogProvider>();
    if (!_hasUnsavedChanges()) {
      provider.resetFieldForm();
      Navigator.pop(context);
      return;
    }
    final discard = await _showUnsavedChangesDialog();
    if (discard && mounted) {
      provider.resetFieldForm();
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Consumer<AddServiceFuelLogProvider>(
        builder: (context, provider, _) {
          /// Tapping empty space doesn't unfocus a text field by default in
          /// Flutter — without this, a `MoboSearchSelectField`/typeahead
          /// field left focused (and its suggestions list open) stays that
          /// way until something else explicitly takes focus, since nothing
          /// about tapping a bare background is inherently "a focus change."
          return SubmitLock(
            locked: provider.isSaveLoading || _isSubmitting,
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: Scaffold(
                appBar: AppBar(
                  surfaceTintColor: Colors.transparent,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  leading: SizedBox(
                    width: 36,
                    height: 36,
                    child: IconButton(
                      icon: HugeIcon(
                        icon: HugeIcons.strokeRoundedArrowLeft01,
                        color: isDarkTheme
                            ? AllDesigns.whiteColor
                            : AllDesigns.blackColor,
                        size: 25,
                      ),
                      onPressed: _handleBack,
                    ),
                  ),
                  title: buildText(
                    text: isEditMode
                        ? "Edit Service / Fuel Log"
                        : "Create Service / Fuel Log",
                    fontSize: 20,
                    color: isDarkTheme
                        ? AllDesigns.whiteColor
                        : AllDesigns.blackColor,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0,
                  ),
                ),

                /// `provider.logId != widget.logId` (not `isLoadingDetails`) is
                /// what gates the spinner: `isLoadingDetails` only flips true
                /// once `fetchServiceLogDetails` actually runs, which is kicked
                /// off from a post-frame callback — so on the very first build
                /// (before that callback fires) it's still `false` and the form
                /// would render with blank fields for a frame. Comparing ids is
                /// true from that very first build (the provider hasn't loaded
                /// *this* record yet), so the spinner shows immediately instead.
                body: (isEditMode && provider.loadDetailsError)
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                "Couldn't load this log.",
                                style: TextStyle(
                                  color: isDarkTheme
                                      ? AllDesigns.whiteColor
                                      : AllDesigns.blackColor,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 16),
                              OutlinedButton(
                                onPressed: provider.isLoadingDetails
                                    ? null
                                    : () => _loadLog(provider),
                                child: const Text("Retry"),
                              ),
                            ],
                          ),
                        ),
                      )
                    : (isEditMode && provider.logId != widget.logId)
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: ResponsiveUtils.constrainedContent(
                          context,
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.start,
                            children: [
                              createFuelLogInfoCard(
                                isDarkTheme: isDarkTheme,
                                title: isEditMode
                                    ? "Edit Fuel / Service Log"
                                    : "Add Fuel / Service Log",
                                children: [
                                  if (isEditMode) ...[
                                    OdooStatusBar(
                                      options: provider.stateOptions,
                                      currentValue: provider.serviceState,
                                      isDarkTheme: isDarkTheme,
                                      isUpdating: provider.isStateUpdating,
                                      onSelect: (value) =>
                                          _changeState(provider, value),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                  _widgetServiceTextFormFieldWidget(
                                    maxLines: 1,
                                    provider: provider,
                                    mainText: "Description (Optional)",
                                    controller: provider.descriptionController,
                                    hintText: "Enter the description",
                                    inputFormatters: [],
                                    keyboardType: TextInputType.text,
                                    isDarkTheme: isDarkTheme,
                                  ),
                                  const SizedBox(height: 10),
                                  MoboSearchSelectField<VehicleItem>(
                                    subText: "Vehicles",
                                    // Provider.validateRequiredFields() enforces this
                                    isRequired: true,
                                    leadingIcon: HugeIcons.strokeRoundedCar05,
                                    controller: provider.vehicleController,
                                    hintText: "Select Vehicle",
                                    dropdownIcon: provider.showVehicleList
                                        ? HugeIcons.strokeRoundedArrowUp01
                                        : HugeIcons.strokeRoundedArrowDown01,
                                    showDropdown: provider.showVehicleList,
                                    isLoading: provider.isVehicleLoading,
                                    onLoadMore: provider.loadMoreVehicles,
                                    isLoadingMore:
                                        provider.isVehicleLoadingMore,
                                    items: provider.filteredVehicles,
                                    onFieldTap: () =>
                                        provider.toggleVehicleList(context),
                                    onSearch: provider.updateVehicleSearch,
                                    onItemTap: provider.selectVehicle,
                                    isItemSelected: (v) =>
                                        provider.selectedVehicle?.id == v.id,
                                    titleBuilder: (v) => v.model.name,
                                    subtitleBuilder: (v) =>
                                        "Plate: ${v.licensePlate}",
                                    isDarkTheme: isDarkTheme,
                                  ),

                                  if (provider.vehicleError)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 16,
                                        top: 6,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          "Vehicle is required",
                                          style: const TextStyle(
                                            color: StatusColors.red,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (provider.vehicleListError)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 16,
                                        top: 6,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          "Couldn't load vehicles — tap the field to retry",
                                          style: const TextStyle(
                                            color: StatusColors.red,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 10),
                                  MoboSearchSelectField(
                                    subText: "Services",
                                    isRequired: true,
                                    leadingIcon: HugeIcons.strokeRoundedTools,
                                    controller: provider.serviceTypeController,
                                    onFieldTap: () =>
                                        provider.toggleServiceList(context),
                                    onSearch: provider.updateServiceTypeSearch,
                                    hintText: "Select Service Type",
                                    dropdownIcon: provider.showServiceList
                                        ? HugeIcons.strokeRoundedArrowUp01
                                        : HugeIcons.strokeRoundedArrowDown01,
                                    showDropdown: provider.showServiceList,
                                    isLoading: provider.isServiceLoading,
                                    onLoadMore: provider.loadMoreServiceTypes,
                                    isLoadingMore:
                                        provider.isServiceLoadingMore,
                                    items: provider.filteredServiceTypes,
                                    titleBuilder: (v) => v.name,
                                    onItemTap: provider.selectServiceType,
                                    isItemSelected: (t) =>
                                        provider.selectedServiceType?.id ==
                                        t.id,
                                    isDarkTheme: isDarkTheme,
                                    createNewLabel: "Create new service type",
                                    onCreateNew: () async {
                                      final name = await CommonDialog.prompt(
                                        context,
                                        title: "New Service Type",
                                        placeholder: "Service type name",
                                        confirmText: "Create",
                                      );
                                      if (name == null || name.isEmpty) return;
                                      final success = await provider
                                          .createAndSelectServiceType(name);
                                      final reason = provider.saveErrorMessage;
                                      if (!context.mounted ||
                                          success ||
                                          reason == null) {
                                        return;
                                      }
                                      CustomSnackbar.showFailure(
                                        context,
                                        title: "Failed to create service type",
                                        message: reason,
                                      );
                                    },
                                  ),
                                  if (provider.serviceError)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 16,
                                        top: 6,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          "Service type is required",
                                          style: const TextStyle(
                                            color: StatusColors.red,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (provider.serviceListError)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 16,
                                        top: 6,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          "Couldn't load service types — tap the field to retry",
                                          style: const TextStyle(
                                            color: StatusColors.red,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 10),
                                  MoboSearchSelectField<DriverItem>(
                                    subText: "Drivers",
                                    leadingIcon: HugeIcons.strokeRoundedUser,
                                    controller: provider.driverController,
                                    hintText: "Select Driver",
                                    dropdownIcon: provider.showDriversList
                                        ? HugeIcons.strokeRoundedArrowUp01
                                        : HugeIcons.strokeRoundedArrowDown01,
                                    showDropdown: provider.showDriversList,
                                    isLoading: provider.isDriverLoading,
                                    onLoadMore: provider.loadMoreDrivers,
                                    isLoadingMore: provider.isDriverLoadingMore,
                                    items: provider.filteredDrivers,
                                    onFieldTap: provider.toggleDriversList,
                                    onSearch: provider.updateDriverSearch,
                                    onItemTap: provider.selectDriver,
                                    isItemSelected: (d) =>
                                        provider.selectedDriver?.id == d.id,
                                    titleBuilder: (d) => d.name,
                                    subtitleBuilder: (d) => d.phone,
                                    leadingBuilder: (d) =>
                                        _buildDriverAvatar(d),
                                    isDarkTheme: isDarkTheme,
                                  ),
                                  if (provider.driverListError)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 16,
                                        top: 6,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          "Couldn't load drivers — tap the field to retry",
                                          style: const TextStyle(
                                            color: StatusColors.red,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 10),
                                  MoboDateField(
                                    label: "Date",
                                    hintText: "Select the Date",
                                    isDark: isDarkTheme,
                                    value: _parseControllerDate(
                                      provider.dateController.text,
                                    ),
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime(2100),
                                    onChanged: provider.setSelectedDate,
                                  ),
                                  const SizedBox(height: 10),
                                  MoboQuantityField(
                                    controller: provider.odometerController,
                                    label: "Odometer Value",
                                    hintText: "Enter the Odometer value",
                                    allowDecimal: true,
                                  ),

                                  const SizedBox(height: 10),
                                  MoboQuantityField(
                                    controller: provider.costController,
                                    label: "Cost",
                                    hintText: "Enter the cost",
                                    allowDecimal: true,
                                  ),
                                  const SizedBox(height: 10),
                                  MoboSearchSelectField<VendorItem>(
                                    subText: "Vendors",
                                    leadingIcon: HugeIcons.strokeRoundedTools,
                                    controller: provider.vendorController,
                                    onFieldTap: provider.toggleVendorsList,
                                    onSearch: provider.updateVendorsSearch,
                                    hintText: "Select Vendors",
                                    dropdownIcon: provider.showVendorsList
                                        ? HugeIcons.strokeRoundedArrowUp01
                                        : HugeIcons.strokeRoundedArrowDown01,
                                    showDropdown: provider.showVendorsList,
                                    isLoading: provider.isVendorLoading,
                                    onLoadMore: provider.loadMoreVendors,
                                    isLoadingMore: provider.isVendorLoadingMore,
                                    items: provider.filteredVendors,
                                    titleBuilder: (v) => v.name,
                                    onItemTap: provider.selectVendor,
                                    isItemSelected: (v) =>
                                        provider.selectedVendor?.id == v.id,
                                    leadingBuilder: (v) =>
                                        _buildVendorAvatar(v),
                                    isDarkTheme: isDarkTheme,
                                  ),
                                  if (provider.vendorListError)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 16,
                                        top: 6,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          "Couldn't load vendors — tap the field to retry",
                                          style: const TextStyle(
                                            color: StatusColors.red,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 10),
                                  _widgetServiceTextFormFieldWidget(
                                    maxLines: 3,
                                    provider: provider,
                                    mainText: "Notes",
                                    controller: provider.notesController,
                                    hintText: "Enter the Description",
                                    inputFormatters: [],
                                    keyboardType: TextInputType.text,
                                    isDarkTheme: isDarkTheme,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                /// Pinned to the bottom of the viewport instead of scrolling with
                /// the form content, so it stays reachable without scrolling all
                /// the way down — same placement as the reference app's sticky
                /// save button (`bottomNavigationBar`, not inline form content).
                /// Hidden during the edit-mode error/loading states, since the
                /// body isn't the form in those states.
                bottomNavigationBar:
                    (isEditMode && provider.loadDetailsError) ||
                        (isEditMode && provider.logId != widget.logId)
                    ? null
                    : Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          10,
                          16,
                          MediaQuery.of(context).padding.bottom + 12,
                        ),

                        /// Rebuilds on every keystroke/selection (all fields are
                        /// controller-backed) so the button state tracks edits.
                        child: ListenableBuilder(
                          listenable: Listenable.merge(
                            _trackedControllers(provider),
                          ),
                          builder: (context, _) {
                            /// Required fields must be filled, and in edit mode
                            /// the Update button stays disabled until something
                            /// actually differs from the loaded record.
                            final bool requiredFilled =
                                provider.canSave &&
                                provider.vehicleController.text
                                    .trim()
                                    .isNotEmpty &&
                                provider.serviceTypeController.text
                                    .trim()
                                    .isNotEmpty;
                            final bool ready =
                                requiredFilled &&
                                (!isEditMode || _hasUnsavedChanges());
                            return MoboSubmitButton(
                              label: isEditMode
                                  ? "Update fuel log"
                                  : "Add fuel log",
                              loadingLabel: isEditMode
                                  ? "Updating..."
                                  : "Adding...",
                              isLoading:
                                  provider.isSaveLoading || _isSubmitting,
                              isReady: ready,
                              onPressed: (isEditMode && !ready)
                                  ? null
                                  : () async {
                                      // Commit whatever field is still focused (e.g.
                                      // the vehicle/service picker) before reading
                                      // its value, so a save right after picking a
                                      // suggestion never races the field's own
                                      // focus-loss handling.
                                      FocusScope.of(context).unfocus();

                                      if (!provider.validateRequiredFields()) {
                                        CustomSnackbar.showError(
                                          context,
                                          "Please fill required fields",
                                        );
                                        return;
                                      }

                                      // Text typed over a choice without picking
                                      // anything must not save the old choice.
                                      provider.validateTypedVehicle(context);
                                      provider.validateTypedService(context);

                                      if (!provider.hasVehicleSelection ||
                                          !provider.hasServiceTypeSelection) {
                                        return;
                                      }

                                      setState(() => _isSubmitting = true);
                                      try {
                                        final isFuel = await provider
                                            .isFuelLog();
                                        final success = isEditMode
                                            ? await provider.updateServiceLog()
                                            : await provider.createServiceLog();

                                        if (!success) {
                                          final reason =
                                              provider.saveErrorMessage;
                                          if (!context.mounted ||
                                              reason == null) {
                                            return;
                                          }
                                          CustomSnackbar.showFailure(
                                            context,
                                            title: isEditMode
                                                ? "Update fuel log unsuccessful"
                                                : "Create fuel log unsuccessful",
                                            message: reason,
                                          );
                                          return;
                                        }

                                        /// Show the tab the log is listed in.
                                        if (!context.mounted) return;
                                        final activityProvider = context
                                            .read<ActivityPageProvider>();
                                        activityProvider.setSelectedActivityLog(
                                          isFuel
                                              ? ActivityTabs.fuel
                                              : ActivityTabs.service,
                                        );
                                        activityProvider.fetchFuelLogActivity();
                                        activityProvider
                                            .fetchServiceActivityDetails();

                                        Navigator.pop(context);

                                        CustomSnackbar.showSuccess(
                                          context,
                                          isEditMode
                                              ? "Successfully updated the log"
                                              : "Successfully added into the Service",
                                        );
                                        if (!isEditMode) {
                                          await ReviewService()
                                              .trackSignificantEvent();
                                        }
                                      } finally {
                                        if (mounted) {
                                          setState(() => _isSubmitting = false);
                                        }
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
      ),
    );
  }

  Widget _buildVendorAvatar(VendorItem vendor) {
    /// Guards against a `false`/stale/truncated `avatar_128` — reads as
    /// "non-null" but isn't valid image data, which throws an uncaught
    /// "Invalid image data" exception on every frame if handed straight to
    /// `MemoryImage`.
    final safeBytes = safeImageBytes(vendor.avatar128);

    return CircleAvatar(
      radius: 20,
      backgroundColor: AllDesigns.greyShade300Color,
      backgroundImage: safeBytes != null ? MemoryImage(safeBytes) : null,
      onBackgroundImageError: safeBytes != null ? (_, __) {} : null,
      child: safeBytes == null
          ? const Icon(Icons.store, color: Colors.black54)
          : null,
    );
  }

  /// A field label.
  Widget buildText({
    required String? text,
    required double? fontSize,
    required Color color,
    required FontWeight fontWeight,
    required double? letterSpacing,

    /// Appends the red bold " *" required marker.
    bool isRequired = false,
  }) {
    return buildFieldLabel(
      text ?? "",
      isRequired: isRequired,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
      ),
    );
  }

  /// Card with a title, a divider and [children] below it.
  Widget createFuelLogInfoCard({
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: buildText(
              letterSpacing: 0,
              text: title,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.blackColor,
            ),
          ),

          Divider(
            height: 1,
            color: isDarkTheme ? Colors.grey[700] : Colors.grey.shade200,
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  /// Labelled text field.
  Widget _widgetServiceTextFormFieldWidget({
    required AddServiceFuelLogProvider provider,
    required String? mainText,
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
          text: mainText,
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
            prefix: icon == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: HugeIcon(
                      icon: icon,
                      color: isDarkTheme
                          ? AllDesigns.whiteColor
                          : AllDesigns.greyShade700Color,
                      size: 22,
                    ),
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

  Widget _buildDriverAvatar(DriverItem driver) {
    Uint8List? imageBytes;
    if (driver.avatar128 != null && driver.avatar128!.isNotEmpty) {
      try {
        imageBytes = base64Decode(driver.avatar128!);
      } on FormatException {
        // Shown with the default icon.
      }
    }

    /// Guards against a `false`/stale/truncated `avatar_128` — reads as
    /// "non-null" but isn't valid image data, which throws an uncaught
    /// "Invalid image data" exception on every frame if handed straight to
    /// `MemoryImage`.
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
}
