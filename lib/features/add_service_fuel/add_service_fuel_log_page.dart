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
import 'dart:typed_data';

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

class AddServiceFuelLogPage extends StatefulWidget {
  /// 0 (default) = create a new log. A real id opens the form pre-filled
  /// for editing that record instead.
  final int logId;

  const AddServiceFuelLogPage({super.key, this.logId = 0});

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
      provider.fetchVehiclesList();
      provider.fetchServiceList();
      provider.fetchVendorsList();
      provider.fetchDriversList();
      if (isEditMode) {
        await provider.fetchServiceLogDetails(widget.logId);
        provider.fetchServiceStateOptions();
        if (!mounted) return;
      }
      _captureInitialSnapshot(provider);
    });
  }

  /// Parses `dateController`'s text (always `yyyy-MM-dd` — see
  /// [AddServiceFuelLogProvider.chooseDate]/`setSelectedDate`) into a
  /// [DateTime] for [MoboDateField]'s `value`. Empty/unparseable text safely
  /// becomes `null` instead of throwing.
  DateTime? _parseControllerDate(String text) {
    if (text.trim().isEmpty) return null;
    return DateTime.tryParse(text.trim());
  }

  /// [AddServiceFuelLogProvider.chooseDate] always restricted new picks to
  /// "today or later" (`firstDate: today`). Preserving that literally here
  /// would crash `showDatePicker` ("initialDate must be on or after
  /// firstDate") the moment an existing record with a genuinely past date is
  /// reopened for editing, since [MoboDateField] seeds its picker straight
  /// from the field's own displayed `value` with no clamp of its own —
  /// unlike `chooseDate`, which only ever clamped its own internal
  /// `initialDate` tracker, never the field's stored value. Falling back to
  /// that stored date (instead of today) only when it's already in the past
  /// keeps the "no backdating a brand-new log" rule for every other case
  /// while still letting a legitimately past-dated record be reopened safely.
  DateTime _serviceDateFirstDate(AddServiceFuelLogProvider provider) {
    final existing = _parseControllerDate(provider.dateController.text);
    final today = DateTime.now();
    if (existing != null && existing.isBefore(today)) {
      return DateTime(existing.year, existing.month, existing.day);
    }
    return today;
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
          return GestureDetector(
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
                              onPressed: () =>
                                  provider.fetchServiceLogDetails(widget.logId),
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
                            if (isEditMode) ...[
                              OdooStatusBar(
                                options: provider.stateOptions,
                                currentValue: provider.serviceState,
                                isDarkTheme: isDarkTheme,
                                isUpdating: provider.isStateUpdating,
                                onSelect: (value) async {
                                  final success = await provider
                                      .updateServiceState(value);
                                  if (!mounted) return;
                                  if (!success) {
                                    CustomSnackbar.showError(
                                      context,
                                      "Couldn't update the service status",
                                    );
                                  }
                                },
                              ),
                              const SizedBox(height: 12),
                            ],
                            createFuelLogInfoCard(
                              isDarkTheme: isDarkTheme,
                              title: isEditMode
                                  ? "Edit Fuel / Service Log"
                                  : "Add Fuel / Service Log",
                              children: [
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
                                  // §6 — provider.validateRequiredFields() enforces this
                                  isRequired: true,
                                  leadingIcon: HugeIcons.strokeRoundedCar05,
                                  controller: provider.vehicleController,
                                  hintText: "Select Vehicle",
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
                                  items: provider.filteredServiceTypes,
                                  titleBuilder: (v) => v.name,
                                  onItemTap: provider.selectServiceType,
                                  isItemSelected: (t) =>
                                      provider.selectedServiceType?.id == t.id,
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
                                    if (!success && mounted) {
                                      CustomSnackbar.showError(
                                        context,
                                        "Failed to create service type",
                                      );
                                    }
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
                                  items: provider.filteredDrivers,
                                  onFieldTap: provider.toggleDriversList,
                                  onSearch: provider.updateDriverSearch,
                                  onItemTap: provider.selectDriver,
                                  isItemSelected: (d) =>
                                      provider.selectedDriver?.id == d.id,
                                  titleBuilder: (d) => d.name,
                                  subtitleBuilder: (d) => d.phone,
                                  leadingBuilder: (d) => _buildDriverAvatar(d),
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
                                  firstDate: _serviceDateFirstDate(provider),
                                  lastDate: DateTime(2100),
                                  onChanged: provider.setSelectedDate,
                                ),
                                const SizedBox(height: 10),
                                MoboQuantityField(
                                  controller: provider.odometerController,
                                  label: "Odometer Value",
                                  hintText: "Enter the Odometer value",
                                  allowDecimal: false,
                                ),

                                const SizedBox(height: 10),
                                MoboQuantityField(
                                  controller: provider.costController,
                                  label: "Cost",
                                  hintText: "Enter the cost",
                                  allowDecimal: false,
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
                                  items: provider.filteredVendors,
                                  titleBuilder: (v) => v.name,
                                  onItemTap: provider.selectVendor,
                                  isItemSelected: (v) =>
                                      provider.selectedVendor?.id == v.id,
                                  leadingBuilder: (v) => _buildVendorAvatar(v),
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
                      child: MoboSubmitButton(
                        label: isEditMode ? "Update fuel log" : "Add fuel log",
                        loadingLabel: isEditMode ? "Updating..." : "Adding...",
                        isLoading: provider.isSaveLoading || _isSubmitting,
                        isReady: provider.canSave,
                        onPressed: () async {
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

                          // Only re-validate the typed text against the
                          // picker list when there isn't already a
                          // concrete selection (from the dropdown, or
                          // trusted from the loaded record) — avoids
                          // redundant re-matching that can only ever
                          // clear a perfectly valid selection.
                          if (provider.selectedVehicle == null) {
                            provider.validateTypedVehicle(context);
                          }
                          if (provider.selectedServiceType == null) {
                            provider.validateTypedService(context);
                          }

                          if (!provider.hasVehicleSelection ||
                              !provider.hasServiceTypeSelection) {
                            return;
                          }

                          setState(() => _isSubmitting = true);
                          try {
                            final success = isEditMode
                                ? await provider.updateServiceLog()
                                : await provider.createServiceLog();

                            if (!success) {
                              if (!mounted) return;
                              CustomSnackbar.showError(
                                context,
                                isEditMode
                                    ? "Update fuel log unsuccessful"
                                    : "Create fuel log unsuccessful",
                              );
                              return;
                            }
                            if (!mounted) return;
                            final activityProvider = context
                                .read<ActivityPageProvider>();
                            activityProvider.setSelectedActivityLog(
                              ActivityTabs.service,
                            );
                            activityProvider.fetchFuelLogActivity();
                            activityProvider.fetchServiceActivityDetails();

                            if (!mounted) return;
                            Navigator.pop(context);

                            CustomSnackbar.showSuccess(
                              context,
                              isEditMode
                                  ? "Successfully updated the log"
                                  : "Successfully added into the Service",
                            );
                            if (!isEditMode) {
                              await ReviewService().trackSignificantEvent();
                            }
                          } catch (e) {
                            if (mounted) {
                              CustomSnackbar.showError(
                                context,
                                "Something went wrong — please try again",
                              );
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _isSubmitting = false);
                            }
                          }
                        },
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }

  ///Widget Vendor Avatar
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

  /// Text Widget
  Widget buildText({
    required String? text,
    required double? fontSize,
    required Color color,
    required FontWeight fontWeight,
    required double? letterSpacing,

    /// §6 — appends the red bold " *" required marker.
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

  /// Service / Fuel info card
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
            padding: const EdgeInsets.all(16),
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
            color: isDarkTheme ? Colors.grey[700] : Colors.grey.shade200,
            indent: 10,
            endIndent: 10,
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  /// Widget Service TextFormField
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

  /// Driver image view
  Widget _buildDriverAvatar(DriverItem driver) {
    Uint8List? imageBytes;
    if (driver.avatar128 != null && driver.avatar128!.isNotEmpty) {
      try {
        imageBytes = base64Decode(driver.avatar128!);
      } catch (_) {}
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
