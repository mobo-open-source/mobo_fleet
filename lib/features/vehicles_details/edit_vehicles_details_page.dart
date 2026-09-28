import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_submit_button.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/designs/widget_snackbar.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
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
import 'package:mobo_projects/shared/widgets/forms/mobo_multi_select_field.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_tags.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:mobo_projects/shared/widgets/dialogs/quick_create_tag_dialog.dart';
import 'package:mobo_projects/shared/widgets/dialogs/common_dialog.dart';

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<VehiclesDetailsProvider>();

      if (isEditMode) {
        provider.fetchVehicleDetails(widget.vehicleId);
      } else {
        provider.initializeAddVehicle();
        provider.fetchVehicleCategories();
      }
    });
  }

  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return Consumer<VehiclesDetailsProvider>(
      builder: (context, provider, child) {
        return Scaffold(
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
                  onTap: () => Navigator.pop(context),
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 10),
                vehicleInfoCard(
                  title: "Vehicle Information",
                  isDarkTheme: isDarkTheme,
                  children: [
                    commonDropDownWidgetCard<VehicleItem>(
                      headText: "Vehicle Information",
                      subText: "Model",
                      // §6 — provider.validateVehicleModel() enforces this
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
                      onFieldTap: () => provider.toggleVehicleList(context),
                      onSearch: provider.updateVehicleSearch,
                      onItemTap: provider.selectVehicle,
                      isItemSelected: (v) =>
                          provider.selectedVehicle?.id == v.id,
                      titleBuilder: (v) => v.model.name,
                      subtitleBuilder: (v) => "Plate: ${v.licensePlate}",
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
                    commonDropDownWidgetCard<Driverfetch.Record>(
                      headText: "Driver Information",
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
                      isDarkTheme: isDarkTheme,
                    ),
                    const SizedBox(height: 10),
                    commonDropDownWidgetCard<Driverfetch.Record>(
                      headText: "Future Driver Information",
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
                      isDarkTheme: isDarkTheme,
                    ),
                    const SizedBox(height: 10),

                    if (provider.isCar)
                      Row(
                        children: [
                          buildTextData(
                            "Plan to Change Car",
                            16,
                            fontWeight: FontWeight.w300,
                            color: isDarkTheme
                                ? AllDesigns.whiteColor
                                : AllDesigns.greyShade500Color,
                          ),
                          Checkbox(
                            value: provider.planToChangeCar,
                            onChanged: provider.setPlanToChangeCar,
                          ),
                        ],
                      ),

                    if (provider.isBike)
                      Row(
                        children: [
                          buildTextData(
                            "Plan to Change Bike",
                            16,
                            fontWeight: FontWeight.w300,
                            color: isDarkTheme
                                ? AllDesigns.whiteColor
                                : AllDesigns.greyShade500Color,
                          ),
                          Checkbox(
                            value: provider.planToChangeBike,
                            onChanged: provider.setPlanToChangeBike,
                          ),
                        ],
                      ),

                    const SizedBox(height: 10),
                    _widgetVehiclesDatePicker(
                      controller: provider.assignedDateController,
                      provider: provider,
                      text: "Assignment Date",
                      isDarkTheme: isDarkTheme,
                      hintText: "Choose Assignment Date",
                    ),
                  ],
                ),

                const SizedBox(height: 10),
                vehicleInfoCard(
                  isDarkTheme: isDarkTheme,

                  title: "Vehicle",
                  children: [
                    commonDropDownWidgetCard<VehicleCategoryItem>(
                      headText: "Vehicle Category",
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
                    _widgetVehiclesDatePicker(
                      controller: provider.orderDateController,
                      provider: provider,
                      text: "Order Date",
                      isDarkTheme: isDarkTheme,
                      hintText: "Choose Order Date",
                    ),

                    const SizedBox(height: 10),
                    _widgetVehiclesDatePicker(
                      controller: provider.registrationDateController,
                      provider: provider,
                      text: "Registration Date",
                      isDarkTheme: isDarkTheme,
                      hintText: "Choose Registration Date",
                    ),
                    const SizedBox(height: 10),
                    _widgetVehiclesDatePicker(
                      controller: provider.cancellationDateController,
                      provider: provider,
                      text: "Cancellation Date",
                      isDarkTheme: isDarkTheme,
                      hintText: "Choose Cancellation Date",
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
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      keyboardType: TextInputType.number,
                      isDarkTheme: isDarkTheme,
                    ),
                    const SizedBox(height: 10),
                    commonDropDownWidgetCard<UserRecord>(
                      isDarkTheme: isDarkTheme,
                      headText: "Fleet Manager",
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
                    Row(
                      children: [
                        buildTextData(
                          "Make Vehicle Available",
                          14.0,
                          fontWeight: FontWeight.w300,
                          color: isDarkTheme
                              ? AllDesigns.whiteColor
                              : AllDesigns.greyShade900Color,
                        ),
                        const SizedBox(width: 12),
                        Checkbox(
                          value: provider.isCarAvailable,
                          onChanged: (bool? value) {
                            provider.vehicleAvailabilityToggle(value);
                          },
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                const SizedBox(height: 20),
                MoboSubmitButton(
                  key: const Key("add_edit_vehicle_key"),
                  label: isEditMode ? "Update" : "Add Vehicle",
                  loadingLabel: isEditMode
                      ? "Vehicle Updating"
                      : "Vehicle Adding",
                  isLoading:
                      provider.isVehiclesDetailsUpdating || _isSubmitting,
                  isReady:
                      isEditMode ||
                      provider.vehicleController.text.trim().isNotEmpty,
                  onPressed: () async {
                    if (!provider.validateVehicleModel()) {
                      CustomSnackbar.showError(
                        context,
                        "Please fill required fields",
                      );
                      return;
                    }

                    final dashboardProvider = context.read<DashboardProvider>();
                    final vehiclesProvider = context.read<VehiclesProvider>();

                    setState(() => _isSubmitting = true);
                    try {
                      bool success;

                      if (isEditMode) {
                        success = await provider.updateVehicleDetails();
                      } else {
                        success = await provider.addNewVehicleDetails();
                      }

                      if (!mounted) return;
                      if (success) {
                        await vehiclesProvider.fetchVehicles(domain: []);
                        await dashboardProvider.refreshDashboard(context);

                        Navigator.of(context).pop();
                        await ReviewService().trackSignificantEvent();
                        CustomSnackbar.showSuccess(
                          context,
                          isEditMode
                              ? "Vehicle updated successfully"
                              : "Vehicle added successfully",
                        );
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
                ),
                const SizedBox(height: 20),
              ],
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

    return CircleAvatar(
      radius: 20,
      backgroundColor: AllDesigns.greyShade300Color,
      backgroundImage: imageBytes != null ? MemoryImage(imageBytes) : null,
      child: imageBytes == null
          ? const Icon(Icons.person, color: Colors.black54)
          : null,
    );
  }

  Widget vehicleInfoCard({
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

  Widget commonDropDownWidgetCard<T>({
    required String headText,
    required String subText,
    List<List<dynamic>>? leadingIcon,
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
    bool? isModelEdit,
    String emptyText = "No data found",
    required bool isDarkTheme,
    bool isRequired = false,

    /// §7 — marks the current value so it reads in the brand colour with a
    /// trailing check, like the rest of the app's dropdowns.
    bool Function(T item)? isItemSelected,

    /// When set, shows a persistent "+ Create new" row above the results
    /// so a value missing from Odoo can be added without leaving this form.
    VoidCallback? onCreateNew,
    String? createNewLabel,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            buildText(
              subText,
              isRequired: isRequired,

              /// Same 14/w500 as this form's text-field labels — a dropdown
              /// label should not read a size larger than the one beside it.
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
              // `onChanged` fires *after* the controller has taken the new
              // text, so guarding on `value == controller.text` was always
              // true for any non-empty input — every keystroke returned early
              // and the list never filtered. Selecting an item sets the
              // controller programmatically, which doesn't call `onChanged`
              // at all, so there is nothing here to guard against.
              onChanged: onSearch,
              style: AppTheme.fieldValueStyle(isDarkTheme),
              decoration: InputDecoration(
                prefixIcon: buildIcon(
                  icon: leadingIcon ?? [],
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade700Color,
                  size: 22,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 22,
                  minHeight: 22,
                ),

                suffixIcon: GestureDetector(
                  onTap: onFieldTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: buildIcon(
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
                padding: const EdgeInsets.only(left: 8, right: 8),
                child: Container(
                  height: 200,
                  decoration: BoxDecoration(
                    color: AppTheme.surface(isDarkTheme),
                    borderRadius: BorderRadius.only(
                      bottomRight: Radius.circular(AppRadius.md),
                      bottomLeft: Radius.circular(AppRadius.md),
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
                        Divider(
                          height: 1,
                          color: AppTheme.cardBorder(isDarkTheme),
                        ),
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
                                separatorBuilder: (context, _) =>
                                    SizedBox(height: 5),
                                itemCount: items.length,
                                itemBuilder: (context, index) {
                                  final item = items[index];
                                  return MoboDropdownOptionTile(
                                    onTap: () => onItemTap(item),
                                    isSelected:
                                        isItemSelected?.call(item) ?? false,
                                    leading: item is Driverfetch.Record
                                        ? _buildDriverAvatar(item)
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
        ),
      ],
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

  Widget _widgetVehiclesDatePicker({
    required TextEditingController controller,
    required VehiclesDetailsProvider provider,
    required String text,
    required bool isDarkTheme,
    required String hintText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text,
          fontSize: 14,
          color: AllDesigns.greyShade500Color,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: controller,
          readOnly: true,

          onTap: () {
            provider.chooseDate(context, controller);
          },
          style: AppTheme.fieldValueStyle(isDarkTheme),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
            prefixIcon: buildIcon(
              icon: HugeIcons.strokeRoundedCalendar03,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade700Color,
              size: 22,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 22,
              minHeight: 22,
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
