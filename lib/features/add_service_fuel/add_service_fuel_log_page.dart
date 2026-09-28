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
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/shared/widgets/forms/field_label.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:mobo_projects/shared/widgets/dialogs/common_dialog.dart';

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<AddServiceFuelLogProvider>(
        context,
        listen: false,
      );
      provider.fetchVehiclesList();
      provider.fetchServiceList();
      provider.fetchVendorsList();
      provider.fetchDriversList();
      if (isEditMode) {
        provider.fetchServiceLogDetails(widget.logId);
        provider.fetchServiceStateOptions();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return Consumer<AddServiceFuelLogProvider>(
      builder: (context, provider, _) {
        return Scaffold(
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
                onPressed: () {
                  provider.resetFieldForm();
                  Navigator.pop(context);
                },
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
                  child: Column(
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
                            final success = await provider.updateServiceState(
                              value,
                            );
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
                          commonDropDownWidgetCard<VehicleItem>(
                            headText: "Vehicle Information",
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
                            subtitleBuilder: (v) => "Plate: ${v.licensePlate}",
                            isDarkTheme: isDarkTheme,
                          ),

                          if (provider.vehicleError)
                            Padding(
                              padding: const EdgeInsets.only(left: 16, top: 6),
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
                              padding: const EdgeInsets.only(left: 16, top: 6),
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
                          commonDropDownWidgetCard(
                            headText: "Service Information",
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
                              padding: const EdgeInsets.only(left: 16, top: 6),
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
                              padding: const EdgeInsets.only(left: 16, top: 6),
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
                          commonDropDownWidgetCard<DriverItem>(
                            headText: "Driver Information",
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
                            isDarkTheme: isDarkTheme,
                          ),
                          if (provider.driverListError)
                            Padding(
                              padding: const EdgeInsets.only(left: 16, top: 6),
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
                          _widgetServiceDatePicker(
                            provider: provider,
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),
                          _widgetServiceTextFormFieldWidget(
                            maxLines: 1,
                            provider: provider,
                            mainText: "Odometer Value",
                            controller: provider.odometerController,
                            hintText: "Enter the Odometer value",
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            keyboardType: TextInputType.number,
                            isDarkTheme: isDarkTheme,
                          ),

                          const SizedBox(height: 10),
                          _widgetServiceTextFormFieldWidget(
                            maxLines: 1,
                            provider: provider,
                            mainText: "Cost",
                            controller: provider.costController,
                            hintText: "Enter the cost",
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            keyboardType: TextInputType.number,
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),
                          commonDropDownWidgetCard(
                            headText: "Vendor Information",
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
                            titleBuilder: (v) => v?.name ?? "",
                            onItemTap: provider.selectVendor,
                            isItemSelected: (v) =>
                                provider.selectedVendor?.id == v.id,
                            isDarkTheme: isDarkTheme,
                          ),
                          if (provider.vendorListError)
                            Padding(
                              padding: const EdgeInsets.only(left: 16, top: 6),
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

                      const SizedBox(height: 20),
                      MoboSubmitButton(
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

                      const SizedBox(height: 30),
                    ],
                  ),
                ),
        );
      },
    );
  }

  ///Widget Vendor Avatar
  Widget _buildVendorAvatar(VendorItem vendor) {
    return CircleAvatar(
      radius: 20,
      backgroundColor: AllDesigns.greyShade300Color,
      backgroundImage: vendor.avatar128 != null
          ? MemoryImage(vendor.avatar128!)
          : null,
      child: vendor.avatar128 == null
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
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface(isDarkTheme),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppTheme.cardBorder(isDarkTheme), width: 0.5),
        boxShadow: AppShadows.card,
      ),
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

  /// Widget Date Picker
  Widget _widgetServiceDatePicker({
    required AddServiceFuelLogProvider provider,
    required bool isDarkTheme,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: "Date",
          fontSize: 14,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade500Color,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: provider.dateController,
          readOnly: true,
          onTap: () {
            provider.chooseDate(context);
          },
          style: AppTheme.fieldValueStyle(isDarkTheme),
          decoration: InputDecoration(
            hintText: "Select the Date",
            hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
            prefixIcon: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedCalendar03,
                color: isDarkTheme
                    ? AllDesigns.whiteColor
                    : AllDesigns.greyShade700Color,
                size: 22,
              ),
            ),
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

  /// Widget common DropDown
  Widget commonDropDownWidgetCard<T>({
    required String headText,
    required String subText,
    required List<List<dynamic>> leadingIcon,
    required TextEditingController controller,
    required VoidCallback onFieldTap,
    required ValueChanged<String> onSearch,
    required String hintText,
    required List<List<dynamic>> dropdownIcon,
    required bool showDropdown,
    required bool isLoading,
    required List<T> items,
    required String Function(T item) titleBuilder,
    String Function(T item)? subtitleBuilder,
    required void Function(T item) onItemTap,
    String emptyText = "No data found",
    required bool isDarkTheme,
    bool isRequired = false,

    /// §7 — marks the current value so it reads in the brand colour with a
    /// trailing check.
    bool Function(T item)? isItemSelected,

    /// When set, shows a persistent "+ Create new" row above the results
    /// so a value missing from Odoo can be added without leaving this form.
    VoidCallback? onCreateNew,
    String? createNewLabel,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: subText,
          isRequired: isRequired,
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
          onTap: onFieldTap,
          onChanged: onSearch,
          style: AppTheme.fieldValueStyle(isDarkTheme),
          decoration: InputDecoration(
            prefixIcon: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: HugeIcon(
                icon: leadingIcon,
                color: isDarkTheme
                    ? AllDesigns.whiteColor
                    : AllDesigns.greyShade700Color,
                size: 22,
              ),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 44,
              minHeight: 44,
            ),

            suffixIcon: GestureDetector(
              onTap: onFieldTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: HugeIcon(
                  icon: dropdownIcon,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade700Color,
                  size: 22,
                ),
              ),
            ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 44,
              minHeight: 44,
            ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 14,
              horizontal: 12,
            ),
            hintText: hintText,
            hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
            filled: true,
            fillColor: AppTheme.inputFill(isDarkTheme),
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
          ),
        ),

        if (showDropdown)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Container(
              height: 200,
              decoration: BoxDecoration(
                color: AppTheme.surface(isDarkTheme),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(AppRadius.md),
                  bottomRight: Radius.circular(AppRadius.md),
                ),
                border: Border.all(color: AppTheme.cardBorder(isDarkTheme)),
              ),
              child: Column(
                children: [
                  if (onCreateNew != null) ...[
                    InkWell(
                      onTap: onCreateNew,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.add_circle_outline,
                              size: 18,
                              color: AppTheme.primaryColor,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              createNewLabel ?? 'Create new',
                              style: const TextStyle(
                                color: AppTheme.primaryColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Divider(height: 1, color: AppTheme.cardBorder(isDarkTheme)),
                  ],
                  Expanded(
                    child: isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : items.isEmpty
                        ? Center(
                            child: Text(
                              emptyText,
                              style: const TextStyle(fontSize: 14),
                            ),
                          )
                        : ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 5),
                            itemBuilder: (context, index) {
                              final item = items[index];

                              /// §7 — current value reads in the brand colour.
                              return MoboDropdownOptionTile(
                                onTap: () => onItemTap(item),
                                isSelected: isItemSelected?.call(item) ?? false,
                                leading: item is DriverItem
                                    ? _buildDriverAvatar(item)
                                    : item is VendorItem
                                    ? _buildVendorAvatar(item)
                                    : null,
                                title: titleBuilder(item),
                                subtitle: subtitleBuilder?.call(item),
                              );
                            },
                          ),
                  ),
                ],
              ),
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
    return CircleAvatar(
      radius: 20,
      backgroundColor: AllDesigns.greyShade300Color,
      backgroundImage: imageBytes != null ? MemoryImage(imageBytes) : null,
      child: imageBytes == null
          ? const Icon(Icons.person, color: Colors.black54)
          : null,
    );
  }
}
