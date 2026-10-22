import 'dart:convert';
import 'package:mobo_projects/models/contract_cost_frequency.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../core/utils/responsive_utils.dart';
import '../../core/utils/safe_image_bytes.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../shared/widgets/attachments/attachments_section.dart';
import '../../shared/widgets/badges/odoo_status_bar.dart';
import 'package:mobo_projects/shared/widgets/forms/field_label.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_quantity_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_date_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_dropdown_field.dart';
import 'package:mobo_projects/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_projects/shared/widgets/dialogs/confirm_discard_dialog.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';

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

  /// Files picked on the create form, uploaded once the log has an id.
  final PendingAttachments _pendingAttachments = PendingAttachments();

  @override
  void dispose() {
    _pendingAttachments.dispose();
    super.dispose();
  }

  /// Snapshot of every tracked controller's text once the form has settled
  /// (today's pre-filled date for a new log, the fetched record's values for
  /// an edit). `_hasUnsavedChanges` diffs against this, since in edit mode
  /// every field arrives pre-filled and an emptiness check would always
  /// report changes.
  final Map<TextEditingController, String> _initialValues = {};
  String _initialFrequency = ContractCostFrequency.defaultValue;

  void _captureInitialSnapshot(AddContractsLogProvider provider) {
    _initialFrequency = provider.costFrequency;
    _initialValues
      ..clear()
      ..addEntries(
        [
          provider.referenceTxtController,
          provider.contractStartDateTxtController,
          provider.includedServiceTypeTxtController,
          provider.contractExpirationTxtController,
          provider.vendorTxtController,
          provider.vehicleTxtController,
          provider.activationCostTxtController,
          provider.recurringCostTxtController,
          provider.costDateTxtController,
          provider.termsConditionsTxtController,
        ].map((c) => MapEntry(c, c.text)),
      );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<AddContractsLogProvider>();
      if (isEditMode) {
        provider.fetchContractStateOptions();
        await provider.fetchContractLogDetails(widget.logId);
      } else {
        provider.setTodayDateIfEmpty(provider.contractStartDateTxtController);
      }
      if (mounted) _captureInitialSnapshot(provider);
    });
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
    return _initialValues.entries.any((e) => e.key.text != e.value) ||
        context.read<AddContractsLogProvider>().costFrequency !=
            _initialFrequency;
  }

  Future<void> _handleBack() async {
    final provider = context.read<AddContractsLogProvider>();
    if (!_hasUnsavedChanges()) {
      provider.resetData();
      Navigator.pop(context);
      return;
    }
    final discard = await _showUnsavedChangesDialog();
    if (discard && mounted) {
      provider.resetData();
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
      child: Consumer<AddContractsLogProvider>(
        builder: (context, provider, _) {
          /// Tapping empty space doesn't unfocus a text field by default in
          /// Flutter — without this, a `MoboSearchDropdownField`/typeahead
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
                              onPressed: () => provider.fetchContractLogDetails(
                                widget.logId,
                              ),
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
                                currentValue: provider.contractState,
                                isDarkTheme: isDarkTheme,
                                isUpdating: provider.isStateUpdating,
                                onSelect: (value) async {
                                  final success = await provider
                                      .updateContractState(value);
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
                                MoboDateField(
                                  label: "Contract Start Date",
                                  isRequired: true,
                                  hintText: "Select Date",
                                  isDark: isDarkTheme,
                                  value: provider.selectedDateFor(
                                    provider.contractStartDateTxtController,
                                  ),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2100),
                                  onChanged: (date) => provider.setDate(
                                    provider.contractStartDateTxtController,
                                    date,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                MoboSearchDropdownField<ServiceTypeItem>(
                                  label: "Type",
                                  hintText: "Search contract Type",
                                  isDark: isDarkTheme,
                                  controller:
                                      provider.includedServiceTypeTxtController,
                                  selectedItem: provider.selectedServiceType,
                                  displayText: (service) => service.name,
                                  onChanged: (service) {
                                    if (service != null) {
                                      provider.selectServiceType(service);
                                    }
                                  },
                                  remoteSearch: provider.searchServiceTypes,
                                  itemBuilder: (context, service) {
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

                                  /// A picker missing a value used to mean
                                  /// leaving the form to add it in the Odoo
                                  /// backend first — this creates it inline.
                                  createNewTooltip: "Create new service type",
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
                                    if (!success && context.mounted) {
                                      CustomSnackbar.showError(
                                        context,
                                        "Failed to create service type",
                                      );
                                    }
                                  },
                                ),

                                const SizedBox(height: 10),
                                MoboDateField(
                                  label: "Contract Expiration Date",
                                  hintText: "Select Date",
                                  isDark: isDarkTheme,
                                  value: provider.selectedDateFor(
                                    provider.contractExpirationTxtController,
                                  ),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2100),
                                  onChanged: (date) => provider.setDate(
                                    provider.contractExpirationTxtController,
                                    date,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                MoboSearchDropdownField<vendor_drivers.Record>(
                                  label: "Vendor (Driver)",
                                  hintText: "Search Driver",
                                  isDark: isDarkTheme,
                                  controller: provider.vendorTxtController,
                                  selectedItem: provider.selectedDriver,
                                  displayText: (driver) =>
                                      driver.completeName ?? "-",
                                  onChanged: (driver) {
                                    if (driver != null) {
                                      provider.selectPartner(driver);
                                    }
                                  },
                                  remoteSearch: provider.searchPartners,
                                  itemBuilder: (context, driver) {
                                    Uint8List? imageBytes;

                                    if (driver.avatar128 != null &&
                                        driver.avatar128!.isNotEmpty) {
                                      try {
                                        imageBytes = base64Decode(
                                          driver.avatar128!,
                                        );
                                      } catch (_) {}
                                    }

                                    /// Guards against a `false`/stale/truncated
                                    /// `avatar_128` — reads as "non-null" but
                                    /// isn't valid image data, which throws an
                                    /// uncaught "Invalid image data" exception
                                    /// on every frame if handed straight to
                                    /// `MemoryImage`.
                                    final safeBytes = safeImageBytes(
                                      imageBytes,
                                    );

                                    return MoboDropdownOptionTile(
                                      onTap: () =>
                                          provider.selectPartner(driver),
                                      isSelected:
                                          provider.vendorTxtController.text
                                              .trim() ==
                                          (driver.completeName ?? "-"),
                                      leading: CircleAvatar(
                                        radius: 22,
                                        backgroundColor:
                                            AllDesigns.greyShade300Color,
                                        backgroundImage: safeBytes != null
                                            ? MemoryImage(safeBytes)
                                            : null,
                                        onBackgroundImageError:
                                            safeBytes != null
                                            ? (_, __) {}
                                            : null,
                                        child: safeBytes == null
                                            ? HugeIcon(
                                                icon:
                                                    HugeIcons.strokeRoundedUser,
                                                color: AllDesigns
                                                    .greyShade700Color,
                                                size: 22,
                                              )
                                            : null,
                                      ),
                                      title: driver.completeName ?? "-",
                                    );
                                  },
                                ),
                                const SizedBox(height: 10),
                              ],
                            ),
                            const SizedBox(height: 15),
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
                                  buildWidgetActivityLog(
                                    context: context,
                                    headText: "Attachments",
                                    index: 3,
                                    isDarkTheme: isDarkTheme,
                                  ),
                                ],
                              ),
                            ),

                            // The view card carries its own 12px top margin, giving the
                            // same 15 above / 12 below tab-bar rhythm as the vehicle
                            // details page.
                            _buildSwitchContractsView(provider, isDarkTheme),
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
                  : SafeArea(
                      top: false,
                      minimum: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        child: MoboSubmitButton(
                          label: isEditMode
                              ? "Update Contract log"
                              : "Add Contract log",
                          loadingLabel: isEditMode
                              ? "Updating..."
                              : "Adding...",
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
                              var attachmentsFailed = 0;
                              final newId = provider.createdLogId;
                              if (!isEditMode &&
                                  newId != null &&
                                  _pendingAttachments.items.isNotEmpty) {
                                attachmentsFailed = await _pendingAttachments
                                    .uploadAll(
                                      resModel: 'fleet.vehicle.log.contract',
                                      resId: newId,
                                    );
                              }
                              if (!mounted) return;
                              final activityProvider = context
                                  .read<ActivityPageProvider>();
                              activityProvider.setSelectedActivityLog(
                                ActivityTabs.contract,
                              );
                              await activityProvider
                                  .fetchContractActivityDetails(
                                    resetPage: true,
                                  );
                              if (!mounted) return;
                              Navigator.pop(context);
                              if (attachmentsFailed > 0) {
                                CustomSnackbar.showError(
                                  context,
                                  "Contract log added, but $attachmentsFailed attachment(s) failed to upload",
                                );
                              } else {
                                CustomSnackbar.showSuccess(
                                  context,
                                  isEditMode
                                      ? "Contract log updated successfully"
                                      : "Contract log added successfully",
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
            ),
          );
        },
      ),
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
      case 3:
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: isEditMode
              ? AttachmentsSection(
                  resModel: 'fleet.vehicle.log.contract',
                  resId: widget.logId,
                  isDarkTheme: isDarkTheme,
                )
              : AttachmentsSection(
                  resModel: 'fleet.vehicle.log.contract',
                  pending: _pendingAttachments,
                  isDarkTheme: isDarkTheme,
                ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  /// Widget Vehicle view
  Widget _vehicleView(AddContractsLogProvider provider, bool isDarkTheme) {
    return MoboCard(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const SizedBox(height: 10),
          MoboSearchDropdownField<VehicleItem>(
            label: "Vehicle",
            isRequired: true,
            hintText: "Search Vehicle",
            isDark: isDarkTheme,
            controller: provider.vehicleTxtController,
            selectedItem: provider.selectedVehicle,
            displayText: (vehicle) => vehicle.model.name,
            onChanged: (vehicle) {
              if (vehicle != null) provider.selectVehicle(vehicle);
            },
            remoteSearch: provider.searchVehicles,
            leadingIcon: HugeIcon(
              icon: HugeIcons.strokeRoundedCar05,
              size: 22,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade700Color,
            ),
            itemBuilder: (context, vehicle) {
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
    return MoboCard(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          MoboQuantityField(
            controller: provider.activationCostTxtController,
            label: "Activation Cost",
            allowDecimal: true,
          ),
          const SizedBox(height: 10),
          MoboDateField(
            label: "Date",
            hintText: "Select Date",
            isDark: isDarkTheme,
            value: provider.selectedDateFor(provider.costDateTxtController),
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            onChanged: (date) =>
                provider.setDate(provider.costDateTxtController, date),
          ),
          const SizedBox(height: 10),
          MoboQuantityField(
            controller: provider.recurringCostTxtController,
            label: "Recurring Cost",
            allowDecimal: true,
            suffixIcon: _frequencySuffix(provider, isDarkTheme),
          ),
        ],
      ),
    );
  }

  /// Odoo's required `cost_frequency`, as a dropdown inside the Recurring
  /// Cost field itself (like Odoo's "$ 4,000.00  Yearly"): the current value
  /// with a chevron, behind a thin divider. A menu of plain text items per the
  /// app's popup-menu convention, the selected one in the brand colour.
  Widget _frequencySuffix(AddContractsLogProvider provider, bool isDark) {
    const primary = AppTheme.primaryColor;
    final current = provider.costFrequency;
    final currentLabel = ContractCostFrequency.label(current);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 1,
          height: 24,
          color: isDark ? Colors.grey[700] : Colors.grey[300],
        ),
        PopupMenuButton<String>(
          key: const Key('contract_cost_frequency_menu'),
          position: PopupMenuPosition.under,
          tooltip: 'Recurring cost frequency',
          initialValue: current,
          onSelected: provider.setCostFrequency,
          itemBuilder: (_) => [
            for (final option in ContractCostFrequency.options)
              PopupMenuItem<String>(
                value: option.$1,
                child: Text(
                  option.$2,
                  style: TextStyle(
                    fontWeight: option.$1 == current
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: option.$1 == current
                        ? primary
                        : (isDark ? Colors.white : Colors.black87),
                  ),
                ),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  currentLabel,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: primary,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: primary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Widget Terms view
  Widget _termsView(AddContractsLogProvider provider, bool isDarkTheme) {
    return MoboCard(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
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
                ? (isDarkTheme ? AllDesigns.whiteColor : AllDesigns.blackColor)
                : AppTheme.surface(isDarkTheme),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: isSelected
                  ? (isDarkTheme
                        ? AllDesigns.whiteColor
                        : AllDesigns.blackColor)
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
                    ? (isDarkTheme
                          ? AllDesigns.blackColor
                          : AllDesigns.whiteColor)
                    : AppTheme.valueColor(isDarkTheme),
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ),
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
