import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_submit_button.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/add_odometer/add_odometer_log_provider.dart';
import 'package:provider/provider.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart'
    as Drivers;
import '../../core/designs/custom_designs.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_projects/shared/widgets/forms/field_label.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_dropdown_option_tile.dart';

class AddOdometerLogPage extends StatefulWidget {
  /// 0 (default) = create a new log. A real id opens the form pre-filled
  /// for editing that record instead.
  final int logId;

  const AddOdometerLogPage({super.key, this.logId = 0});

  @override
  State<AddOdometerLogPage> createState() => _AddOdometerLogPageState();
}

class _AddOdometerLogPageState extends State<AddOdometerLogPage> {
  bool get isEditMode => widget.logId > 0;

  /// Spans the whole tap-to-navigate flow (write/create + activity-list
  /// refresh + pop), not just the provider's RPC-scoped `isSaveLoading`, so
  /// the button can't be double-tapped while any of that is in flight.
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<AddOdometerLogProvider>(
        context,
        listen: false,
      );
      if (isEditMode) {
        provider.fetchOdometerLogDetails(widget.logId);
      } else {
        provider.setTodayDateIfEmpty();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;

    /// §6 — every field on this form shares the one filled-input surface.
    final Color commonFillColor = AppTheme.inputFill(isDarkTheme);

    return Consumer<AddOdometerLogProvider>(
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
                  provider.resetData();
                  Navigator.pop(context);
                },
              ),
            ),
            title: buildText(
              text: isEditMode ? "Edit Odometer Log" : "Create Odometer Log",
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
          /// once `fetchOdometerLogDetails` actually runs, which is kicked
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
                          "Couldn't load this odometer log.",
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
                              provider.fetchOdometerLogDetails(widget.logId),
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
                      createOdometerLogInfoCard(
                        isDarkTheme: isDarkTheme,
                        title: isEditMode
                            ? "Edit Odometer Log"
                            : "Add Odometer Log",
                        children: [
                          _widgetDatePicker(
                            provider: provider,
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),
                          commonTypeAhead<VehicleItem>(
                            fillColor: commonFillColor,
                            label: "Vehicle",
                            isRequired: true, // §6 — validated in the provider
                            controller: provider.vehicleController,
                            isDarkTheme: isDarkTheme,

                            suggestionsCallback: provider.searchVehicles,
                            suggestionItemBuilder: (context, vehicle) {
                              /// §7 — current value reads in the brand colour.
                              return MoboDropdownOptionTile(
                                onTap: () => provider.selectVehicle(vehicle),
                                isSelected:
                                    provider.selectedVehicleId == vehicle.id,
                                leading: Icon(
                                  vehicle.vehicleType == 'car'
                                      ? Icons.directions_car
                                      : Icons.two_wheeler,
                                  color: isDarkTheme
                                      ? Colors.white
                                      : Colors.black87,
                                ),
                                title: vehicle.model.name,
                                subtitle: "Plate: ${vehicle.licensePlate}",
                              );
                            },
                            onSelected: provider.selectVehicle,
                            fieldBuilder: (context, controller, focusNode) {
                              return TextFormField(
                                controller: controller,
                                focusNode: focusNode,
                                cursorColor: AppTheme.primaryColor,
                                style: AppTheme.fieldValueStyle(isDarkTheme),
                                decoration: InputDecoration(
                                  hintText: "Search Vehicle",
                                  hintStyle: AppTheme.fieldHintStyle(
                                    isDarkTheme,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.directions_car,
                                    color: isDarkTheme
                                        ? AllDesigns.whiteColor
                                        : AllDesigns.greyShade700Color,
                                  ),
                                  filled: true,
                                  fillColor: commonFillColor,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    borderSide: BorderSide.none,
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    borderSide: const BorderSide(
                                      color: AppTheme.primaryColor,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          commonTypeAhead<Drivers.Record>(
                            label: "Driver",
                            controller: provider.driverController,
                            isDarkTheme: isDarkTheme,
                            suggestionsCallback: provider.searchDrivers,
                            fillColor: commonFillColor,

                            suggestionItemBuilder: (context, driver) {
                              Uint8List? imageBytes;

                              if (driver.avatar128 != null &&
                                  driver.avatar128!.isNotEmpty) {
                                try {
                                  imageBytes = base64Decode(driver.avatar128!);
                                } catch (_) {}
                              }

                              return MoboDropdownOptionTile(
                                onTap: () => provider.selectDriver(driver),
                                isSelected:
                                    provider.selectedDriverId == driver.id,
                                leading: CircleAvatar(
                                  radius: 22,
                                  backgroundColor: AllDesigns.greyShade300Color,
                                  backgroundImage: imageBytes != null
                                      ? MemoryImage(imageBytes)
                                      : null,
                                  child: imageBytes == null
                                      ? const Icon(
                                          Icons.person,
                                          color: Colors.black87,
                                        )
                                      : null,
                                ),
                                title: driver.completeName ?? "",
                                subtitle: driver.phone ?? "",
                              );
                            },

                            onSelected: provider.selectDriver,

                            fieldBuilder: (context, controller, focusNode) {
                              return TextFormField(
                                controller: controller,
                                focusNode: focusNode,
                                cursorColor: AppTheme.primaryColor,
                                style: AppTheme.fieldValueStyle(isDarkTheme),
                                decoration: InputDecoration(
                                  hintText: "Search Driver",
                                  hintStyle: AppTheme.fieldHintStyle(
                                    isDarkTheme,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.person,
                                    color: isDarkTheme
                                        ? AllDesigns.whiteColor
                                        : AllDesigns.greyShade700Color,
                                  ),
                                  filled: true,
                                  fillColor: commonFillColor,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    borderSide: BorderSide.none,
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    borderSide: const BorderSide(
                                      color: AppTheme.primaryColor,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          _widgetFutureDriver(
                            provider: provider,
                            isDarkTheme: isDarkTheme,
                          ),
                          const SizedBox(height: 10),
                          _widgetOdometerValue(
                            provider: provider,
                            isDarkTheme: isDarkTheme,
                            commonFillColor: commonFillColor,
                          ),
                          const SizedBox(height: 20),

                          MoboSubmitButton(
                            label: isEditMode
                                ? "Update odometer log"
                                : "Add odometer log",
                            loadingLabel: isEditMode
                                ? "Updating..."
                                : "Adding...",
                            isLoading: provider.isSaveLoading || _isSubmitting,
                            isReady: provider.canSave,
                            onPressed: provider.canSave
                                ? () async {
                                    setState(() => _isSubmitting = true);
                                    try {
                                      final success = isEditMode
                                          ? await provider.updateOdometerLog()
                                          : await provider.createOdometerLog();
                                      if (!success) {
                                        if (!mounted) return;
                                        CustomSnackbar.showError(
                                          context,
                                          isEditMode
                                              ? "Failed to update odometer log"
                                              : "Failed to add odometer log",
                                        );
                                        return;
                                      }
                                      if (!mounted) return;
                                      final activityProvider = context
                                          .read<ActivityPageProvider>();

                                      activityProvider.setSelectedActivityLog(
                                        ActivityTabs.odometer,
                                      );

                                      await activityProvider
                                          .fetchOdometerActivityDetails(
                                            resetPage: true,
                                          );

                                      if (!mounted) return;
                                      Navigator.pop(context);

                                      CustomSnackbar.showSuccess(
                                        context,
                                        isEditMode
                                            ? "Odometer log updated successfully"
                                            : "Odometer log added successfully",
                                      );
                                    } finally {
                                      if (mounted) {
                                        setState(() => _isSubmitting = false);
                                      }
                                    }
                                  }
                                : null,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _widgetFutureDriver({
    required AddOdometerLogProvider provider,
    required bool isDarkTheme,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: "Driver (Employee)",
          fontSize: 14,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade500Color,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: provider.driverEmployeeController,
          readOnly: true,
          style: AppTheme.fieldValueStyle(isDarkTheme),
          decoration: InputDecoration(
            hintText: "Select Driver Employee",
            hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
            prefixIcon: Icon(
              Icons.person_outline,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade700Color,
            ),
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
      ],
    );
  }

  Widget commonTypeAhead<T>({
    required String label,
    required TextEditingController controller,
    required bool isDarkTheme,
    required Color fillColor,
    bool isRequired = false,

    required Future<List<T>> Function(String) suggestionsCallback,
    required Widget Function(BuildContext, T) suggestionItemBuilder,
    required void Function(T) onSelected,
    required Widget Function(
      BuildContext context,
      TextEditingController controller,
      FocusNode focusNode,
    )
    fieldBuilder,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: label,
          isRequired: isRequired,
          fontSize: 14,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade500Color,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        ),
        const SizedBox(height: 10),
        TypeAheadField<T>(
          constraints: BoxConstraints(maxHeight: 220),
          controller: controller,
          debounceDuration: const Duration(milliseconds: 300),
          suggestionsCallback: suggestionsCallback,
          itemBuilder: suggestionItemBuilder,
          onSelected: onSelected,
          builder: fieldBuilder,
          emptyBuilder: (context) {
            /// The background belongs on the Material: a ListTile's own
            /// tileColor paints on the nearest Material ancestor, so setting
            /// it here would be hidden by the suggestion box's decoration.
            return Material(
              color: AppTheme.surface(isDarkTheme),
              child: ListTile(
                title: Text(
                  "No data found",
                  style: TextStyle(
                    fontSize: 14,
                    color: AppTheme.secondaryLabelColor(isDarkTheme),
                  ),
                ),
              ),
            );
          },
          loadingBuilder: (context) {
            return Material(
              color: AppTheme.surface(isDarkTheme),
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _widgetOdometerValue({
    required AddOdometerLogProvider provider,
    required bool isDarkTheme,
    required Color commonFillColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: "Odometer Value",
          fontSize: 14,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade500Color,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        ),

        const SizedBox(height: 10),
        TextFormField(
          controller: provider.odometerController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(
              RegExp(r'^\d*\.?\d{0,2}$'), // allows decimals safely
            ),
          ],
          onChanged: provider.setOdometerValue,
          style: AppTheme.fieldValueStyle(isDarkTheme),
          decoration: InputDecoration(
            hintText: "Enter odometer value",
            hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
            prefixIcon: Icon(
              Icons.speed,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade700Color,
            ),
            filled: true,
            fillColor: commonFillColor,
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
      ],
    );
  }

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

  Widget createOdometerLogInfoCard({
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

  Widget _widgetDatePicker({
    required AddOdometerLogProvider provider,
    required bool isDarkTheme,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: "Date",
          isRequired: true,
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
      ],
    );
  }
}
