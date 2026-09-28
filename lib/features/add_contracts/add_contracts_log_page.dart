import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_submit_button.dart';
import 'package:mobo_projects/models/model_service_type_list.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/add_contracts/add_contracts_log_provider.dart';
import 'package:provider/provider.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart'
    as vendor_drivers;
import '../../core/designs/custom_designs.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../shared/widgets/attachments/attachments_section.dart';
import '../../shared/widgets/badges/odoo_status_bar.dart';
import 'package:mobo_projects/shared/widgets/forms/field_label.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:mobo_projects/shared/widgets/dialogs/common_dialog.dart';

class AddContractsLogPage extends StatefulWidget {
  /// 0 (default) = create a new log. A real id opens the form pre-filled
  /// for editing that record instead.
  final int logId;

  const AddContractsLogPage({super.key, this.logId = 0});

  @override
  State<AddContractsLogPage> createState() => _AddContractsLogPageState();
}

class _AddContractsLogPageState extends State<AddContractsLogPage> {
  bool get isEditMode => widget.logId > 0;

  /// Spans the whole tap-to-navigate flow (write/create + activity-list
  /// refresh + pop), not just the provider's RPC-scoped `isSaveLoading`, so
  /// the button can't be double-tapped while any of that is in flight.
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AddContractsLogProvider>();
      if (isEditMode) {
        provider.fetchContractLogDetails(widget.logId);
        provider.fetchContractStateOptions();
      } else {
        provider.setTodayDateIfEmpty(provider.contractStartDateTxtController);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;

    /// §6 — every field on this form shares the one filled-input surface.
    final Color commonFillColor = AppTheme.inputFill(isDarkTheme);
    return Consumer<AddContractsLogProvider>(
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
            title: Text(
              isEditMode ? "Edit Contracts Log" : "Create Contracts Log",
              style: TextStyle(
                fontSize: 20,
                color: isDarkTheme
                    ? AllDesigns.whiteColor
                    : AllDesigns.blackColor,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
            ),
          ),

          /// `provider.logId != widget.logId` (not `isLoadingDetails`) is
          /// what gates the spinner: `isLoadingDetails` only flips true
          /// once `fetchContractLogDetails` actually runs, which is kicked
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
                          "Couldn't load this contract log.",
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
                              provider.fetchContractLogDetails(widget.logId),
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
                          currentValue: provider.contractState,
                          isDarkTheme: isDarkTheme,
                          isUpdating: provider.isStateUpdating,
                          onSelect: (value) async {
                            final success = await provider.updateContractState(
                              value,
                            );
                            if (!mounted) return;
                            if (!success) {
                              CustomSnackbar.showError(
                                context,
                                "Couldn't update the contract status",
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      createContractLogInfoCard(
                        isDarkTheme: isDarkTheme,
                        title: "Information",
                        children: [
                          _widgetTextFieldValue(
                            provider: provider,
                            isDarkTheme: isDarkTheme,
                            controller: provider.referenceTxtController,
                            text: "Reference",
                            hintText: "Enter Reference",

                            icon: HugeIcons.strokeRoundedNotebook02,
                          ),
                          const SizedBox(height: 10),
                          _widgetDatePicker(
                            provider: provider,
                            isDarkTheme: isDarkTheme,
                            textField: "Contract Start Date",
                            isRequired: true,
                            controller: provider.contractStartDateTxtController,
                            hintText: "Select Date",
                          ),
                          const SizedBox(height: 10),
                          commonTypeAhead<ServiceTypeItem>(
                            hideOnEmpty: false,
                            label: "Type",
                            controller:
                                provider.includedServiceTypeTxtController,
                            isDarkTheme: isDarkTheme,
                            suggestionsCallback: provider.searchServiceTypes,
                            suggestionItemBuilder: (context, service) {
                              /// §7 — current value reads in the brand colour.
                              return MoboDropdownOptionTile(
                                onTap: () =>
                                    provider.selectServiceType(service),
                                isSelected:
                                    provider.selectedServiceTypeId ==
                                    service.id,
                                leading: HugeIcon(
                                  icon: HugeIcons.strokeRoundedTools,
                                  color: isDarkTheme
                                      ? AllDesigns.whiteColor
                                      : AllDesigns.greyShade700Color,
                                  size: 22,
                                ),
                                title: service.name,
                                subtitle: service.category,
                              );
                            },
                            onSelected: provider.selectServiceType,
                            fieldBuilder: (context, controller, focusNode) {
                              return TextFormField(
                                controller: controller,
                                focusNode: focusNode,
                                cursorColor: AppTheme.primaryColor,
                                style: AppTheme.fieldValueStyle(isDarkTheme),
                                decoration: InputDecoration(
                                  hintText: "Search contract Type",
                                  hintStyle: AppTheme.fieldHintStyle(
                                    isDarkTheme,
                                  ),

                                  /// A picker missing a value used to mean
                                  /// leaving the form to add it in the Odoo
                                  /// backend first — this creates it inline.
                                  suffixIcon: IconButton(
                                    tooltip: "Create new service type",
                                    icon: const Icon(
                                      Icons.add_circle_outline,
                                      color: AppTheme.primaryColor,
                                    ),
                                    onPressed: () async {
                                      final name = await CommonDialog.prompt(
                                        context,
                                        title: "New Service Type",
                                        placeholder: "Service type name",
                                        confirmText: "Create",
                                      );
                                      if (name == null || name.isEmpty) {
                                        return;
                                      }
                                      final success = await provider
                                          .createAndSelectServiceType(name);
                                      if (!success && context.mounted) {
                                        CustomSnackbar.showError(
                                          context,
                                          "Failed to create service type",
                                        );
                                      }
                                    },
                                  ),
                                  filled: true,
                                  fillColor: commonFillColor,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    borderSide: BorderSide.none,
                                  ),
                                  enabledBorder: OutlineInputBorder(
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
                          _widgetDatePicker(
                            provider: provider,
                            isDarkTheme: isDarkTheme,
                            textField: "Contract Expiration Date",
                            controller:
                                provider.contractExpirationTxtController,
                            hintText: "Select Date",
                          ),
                          const SizedBox(height: 10),
                          commonTypeAhead<vendor_drivers.Record>(
                            label: "Vendor (Driver)",
                            controller: provider.vendorTxtController,
                            isDarkTheme: isDarkTheme,
                            hideOnEmpty: false,
                            suggestionsCallback: provider.searchPartners,
                            suggestionItemBuilder: (context, driver) {
                              Uint8List? imageBytes;

                              if (driver.avatar128 != null &&
                                  driver.avatar128!.isNotEmpty) {
                                try {
                                  imageBytes = base64Decode(driver.avatar128!);
                                } catch (_) {}
                              }

                              return MoboDropdownOptionTile(
                                onTap: () => provider.selectPartner(driver),
                                isSelected:
                                    provider.vendorTxtController.text.trim() ==
                                    (driver.completeName ?? "-"),
                                leading: CircleAvatar(
                                  radius: 22,
                                  backgroundColor: AllDesigns.greyShade300Color,
                                  backgroundImage: imageBytes != null
                                      ? MemoryImage(imageBytes)
                                      : null,
                                  child: imageBytes == null
                                      ? HugeIcon(
                                          icon: HugeIcons.strokeRoundedUser,
                                          color: AllDesigns.greyShade700Color,
                                          size: 22,
                                        )
                                      : null,
                                ),
                                title: driver.completeName ?? "-",
                              );
                            },

                            onSelected: provider.selectPartner,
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
                                  filled: true,
                                  fillColor: commonFillColor,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    borderSide: BorderSide.none,
                                  ),
                                  enabledBorder: OutlineInputBorder(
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
                        ],
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            buildWidgetActivityLog(
                              context: context,
                              headText: "Vehicle",
                              index: 0,
                              isDarkTheme: isDarkTheme,
                            ),
                            buildWidgetActivityLog(
                              context: context,
                              headText: "Cost",
                              index: 1,
                              isDarkTheme: isDarkTheme,
                            ),
                            buildWidgetActivityLog(
                              context: context,
                              headText: "Terms and Conditions",
                              index: 2,
                              isDarkTheme: isDarkTheme,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 15),
                      _buildSwitchContractsView(provider, isDarkTheme),
                      if (isEditMode) ...[
                        const SizedBox(height: 15),
                        AttachmentsSection(
                          resModel: 'fleet.vehicle.log.contract',
                          resId: widget.logId,
                          isDarkTheme: isDarkTheme,
                        ),
                      ],
                      const SizedBox(height: 30),
                      MoboSubmitButton(
                        label: isEditMode
                            ? "Update Contract log"
                            : "Add Contract log",
                        loadingLabel: isEditMode ? "Updating..." : "Adding...",
                        isLoading: provider.isSaveLoading || _isSubmitting,
                        isReady: provider.canSave,
                        onPressed: () async {
                          if (provider.selectedVehicleId == null) {
                            CustomSnackbar.showError(
                              context,
                              "Please select a vehicle",
                            );
                            return;
                          }
                          setState(() => _isSubmitting = true);
                          try {
                            final success = isEditMode
                                ? await provider.updateContractLog()
                                : await provider.createContractLog();
                            if (!success) {
                              if (!mounted) return;
                              final reason = provider.saveErrorMessage;
                              final action = isEditMode
                                  ? "Failed to update contract log"
                                  : "Failed to add contract log";
                              CustomSnackbar.showError(
                                context,
                                reason == null ? action : "$action: $reason",
                              );
                              return;
                            }
                            if (!mounted) return;
                            final activityProvider = context
                                .read<ActivityPageProvider>();
                            activityProvider.setSelectedActivityLog(
                              ActivityTabs.contract,
                            );
                            await activityProvider.fetchContractActivityDetails(
                              resetPage: true,
                            );
                            if (!mounted) return;
                            Navigator.pop(context);
                            CustomSnackbar.showSuccess(
                              context,
                              isEditMode
                                  ? "Contract log updated successfully"
                                  : "Contract log added successfully",
                            );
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

  /// widget switch Contracts
  Widget _buildSwitchContractsView(
    AddContractsLogProvider provider,
    bool isDarkTheme,
  ) {
    switch (provider.selectedActivityIndex) {
      case 0:
        return _vehicleView(provider, isDarkTheme);
      case 1:
        return _costView(provider, isDarkTheme);
      case 2:
        return _termsView(provider, isDarkTheme);
      default:
        return const SizedBox.shrink();
    }
  }

  /// Widget Vehicle view
  Widget _vehicleView(AddContractsLogProvider provider, bool isDarkTheme) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface(isDarkTheme),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppTheme.cardBorder(isDarkTheme), width: 0.5),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          commonTypeAhead<VehicleItem>(
            hideOnEmpty: false,
            label: "Vehicle",
            isRequired: true,
            controller: provider.vehicleTxtController,
            isDarkTheme: isDarkTheme,
            suggestionsCallback: provider.searchVehicles,
            suggestionItemBuilder: (context, vehicle) {
              return MoboDropdownOptionTile(
                onTap: () => provider.selectVehicle(vehicle),
                isSelected: provider.selectedVehicleId == vehicle.id,
                leading: HugeIcon(
                  icon: vehicle.vehicleType == 'car'
                      ? HugeIcons.strokeRoundedCar05
                      : HugeIcons.strokeRoundedMotorbike02,
                  color: isDarkTheme ? AllDesigns.whiteColor : Colors.black87,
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
                  hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
                  prefixIcon: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedCar05,
                      size: 22,
                      color: isDarkTheme
                          ? AllDesigns.whiteColor
                          : AllDesigns.greyShade700Color,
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
              );
            },
          ),
          const SizedBox(height: 10),
          _widgetTextFormFieldValue(
            provider: provider,
            isDarkTheme: isDarkTheme,
            controller: provider.driverPurchaseTxtController,
            maxLines: 1,
            text: "Driver",
            hintText: "Set by the selected vehicle",
            isReadOnly: true,
          ),
        ],
      ),
    );
  }

  /// Widget Cost view
  Widget _costView(AddContractsLogProvider provider, bool isDarkTheme) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface(isDarkTheme),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppTheme.cardBorder(isDarkTheme), width: 0.5),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        children: [
          _widgetTextFormFieldValue(
            provider: provider,
            isDarkTheme: isDarkTheme,
            controller: provider.activationCostTxtController,
            maxLines: 1,
            text: "Activation Cost",
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
            ],
          ),
          const SizedBox(height: 10),
          _widgetDatePicker(
            provider: provider,
            isDarkTheme: isDarkTheme,
            textField: "Date",
            controller: provider.costDateTxtController,
            hintText: "Select Date",
          ),
          const SizedBox(height: 10),
          _widgetTextFormFieldValue(
            text: "Recurring Cost",
            provider: provider,
            isDarkTheme: isDarkTheme,
            controller: provider.recurringCostTxtController,
            maxLines: 1,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
            ],
          ),
        ],
      ),
    );
  }

  /// Widget Terms view
  Widget _termsView(AddContractsLogProvider provider, bool isDarkTheme) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface(isDarkTheme),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppTheme.cardBorder(isDarkTheme), width: 0.5),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        children: [
          _widgetTextFormFieldValue(
            provider: provider,
            isDarkTheme: isDarkTheme,
            controller: provider.termsConditionsTxtController,
            maxLines: 3,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            hintText:
                "Write here all other information relative to this contract ",
          ),
        ],
      ),
    );
  }

  /// Widgets for Additional Fields
  /// Shared filled field (§6). Defaults to the decimal keypad because most of
  /// its uses are the cost fields; text fields pass their own [keyboardType].
  ///
  /// [isReadOnly] renders a value the form only ever *displays* — currently the
  /// driver, which Odoo derives from the vehicle (`purchaser_id` is
  /// `related='vehicle_id.driver_id'`). It used to be an ordinary input, so it
  /// accepted typing that was never sent anywhere.
  Widget _widgetTextFormFieldValue({
    required AddContractsLogProvider provider,
    required bool isDarkTheme,
    required TextEditingController controller,
    List<TextInputFormatter>? inputFormatters,
    String? hintText,
    String? text,
    int? maxLines,
    TextInputType keyboardType = const TextInputType.numberWithOptions(
      decimal: true,
    ),
    TextCapitalization textCapitalization = TextCapitalization.none,
    bool isReadOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: text,
          fontSize: 14,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade500Color,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        ),
        const SizedBox(height: 10),
        TextFormField(
          maxLines: maxLines,
          controller: controller,
          readOnly: isReadOnly,
          enableInteractiveSelection: !isReadOnly,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          inputFormatters: inputFormatters,
          cursorColor: AppTheme.primaryColor,
          style: isReadOnly
              /// Muted so a derived value doesn't read as something editable.
              ? AppTheme.fieldValueStyle(
                  isDarkTheme,
                ).copyWith(color: AppTheme.secondaryLabelColor(isDarkTheme))
              : AppTheme.fieldValueStyle(isDarkTheme),
          decoration: InputDecoration(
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
      ],
    );
  }

  /// Widget Activity Log
  Widget buildWidgetActivityLog({
    required BuildContext context,
    required String? headText,
    required int index,
    required bool isDarkTheme,
  }) {
    final provider = Provider.of<AddContractsLogProvider>(context);
    final bool isSelected = provider.selectedActivityIndex == index;

    return InkWell(
      onTap: () {
        provider.setSelectedActivityLog(index);
      },
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
        child: Container(
          decoration: BoxDecoration(
            color: isSelected
                ? AppTheme.primaryColor
                : AppTheme.surface(isDarkTheme),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: isSelected
                  ? AppTheme.primaryColor
                  : AppTheme.cardBorder(isDarkTheme),
              width: 1.5,
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
          child: Center(
            child: Text(
              headText ?? "",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isSelected
                    ? AllDesigns.whiteColor
                    : AppTheme.valueColor(isDarkTheme),
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Widget TypeAhead
  Widget commonTypeAhead<T>({
    required String label,
    bool isRequired = false,
    required TextEditingController controller,
    required bool isDarkTheme,
    required bool hideOnEmpty,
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
          hideOnEmpty: hideOnEmpty,
          hideOnLoading: false,
          hideOnError: true,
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

  /// Widget TextField with value
  Widget _widgetTextFieldValue({
    required AddContractsLogProvider provider,
    required bool isDarkTheme,
    required String text,
    required String hintText,
    List<TextInputFormatter>? inputFormatters,
    required TextEditingController controller,
    void Function(String)? onChanged,
    List<List<dynamic>>? icon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: text,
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
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          cursorColor: AppTheme.primaryColor,
          style: AppTheme.fieldValueStyle(isDarkTheme),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
            prefixIcon: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: HugeIcon(
                icon: icon ?? [],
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

  /// Contract Log Info Card
  Widget createContractLogInfoCard({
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

  /// Widget Date Picker
  Widget _widgetDatePicker({
    required AddContractsLogProvider provider,
    required bool isDarkTheme,
    required String textField,
    required TextEditingController controller,
    required String hintText,
    bool isRequired = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: textField,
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
          readOnly: true,
          onTap: () => provider.chooseDate(context, controller),
          style: AppTheme.fieldValueStyle(isDarkTheme),
          decoration: InputDecoration(
            hintText: hintText,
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

  /// widget Text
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
}
