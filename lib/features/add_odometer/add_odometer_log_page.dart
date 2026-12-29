import 'package:mobo_projects/shared/widgets/forms/submit_lock.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_submit_button.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/add_odometer/add_odometer_log_provider.dart';
import 'package:provider/provider.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart'
    as drivers;
import '../../core/designs/custom_designs.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/responsive_utils.dart';
import '../../core/utils/safe_image_bytes.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_projects/shared/widgets/dialogs/confirm_discard_dialog.dart';
import 'package:mobo_projects/shared/widgets/forms/field_label.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_date_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_quantity_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_dropdown_field.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';

/// Form for creating or editing an odometer reading.
class AddOdometerLogPage extends StatefulWidget {
  /// 0 (default) = create a new log. A real id opens the form pre-filled
  /// for editing that record instead.
  final int logId;

  /// When set (create mode), this vehicle is pre-selected.
  final int? vehicleId;

  const AddOdometerLogPage({super.key, this.logId = 0, this.vehicleId});

  @override
  State<AddOdometerLogPage> createState() => _AddOdometerLogPageState();
}

class _AddOdometerLogPageState extends State<AddOdometerLogPage> {
  bool get isEditMode => widget.logId > 0;

  /// Spans the whole tap-to-navigate flow (write/create + activity-list
  /// refresh + pop), not just the provider's RPC-scoped `isSaveLoading`, so
  /// the button can't be double-tapped while any of that is in flight.
  bool _isSubmitting = false;

  /// Snapshot of every user-editable controller's text, taken once the form
  /// has finished settling into its starting state — empty controllers for
  /// a brand-new log, or the fetched record's values once
  /// [AddOdometerLogProvider.fetchOdometerLogDetails] resolves for an
  /// existing one. [_hasUnsavedChanges] diffs against this rather than just
  /// checking "is anything non-empty", because the date field is always
  /// auto-filled with today's date via `setTodayDateIfEmpty()` on a new log
  /// (and every field is pre-filled in edit mode) — a plain emptiness check
  /// would wrongly flag the form as dirty before the user has touched it.
  Map<String, String> _initialValues = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = Provider.of<AddOdometerLogProvider>(
        context,
        listen: false,
      );

      /// Start from a clean form: the provider is app-wide, and an answer for
      /// the log opened before may still be on its way.
      provider.resetData();
      provider.checkDriverField();
      if (isEditMode) {
        await _loadLog(provider);
        return;
      }
      provider.setTodayDateIfEmpty();
      if (widget.vehicleId != null) {
        await provider.prefillVehicle(widget.vehicleId!);
      }
      if (mounted) _captureInitialValues(provider);
    });
  }

  /// Loads the log being edited, on opening and on Retry.
  Future<void> _loadLog(AddOdometerLogProvider provider) async {
    await provider.fetchOdometerLogDetails(widget.logId);
    if (mounted) _captureInitialValues(provider);
  }

  void _captureInitialValues(AddOdometerLogProvider provider) {
    _initialValues = {
      'date': provider.dateController.text,
      'vehicle': provider.vehicleController.text,
      'driver': provider.driverController.text,
      'odometer': provider.odometerController.text,
    };
  }

  /// Parses `dateController`'s text (always `yyyy-MM-dd` — see
  /// [AddOdometerLogProvider.setSelectedDate]) into a [DateTime] for
  /// [MoboDateField]'s `value`. Empty/unparseable text safely becomes `null`
  /// instead of throwing.
  DateTime? _parseControllerDate(String text) {
    if (text.trim().isEmpty) return null;
    return DateTime.tryParse(text.trim());
  }

  bool _hasUnsavedChanges() {
    final provider = Provider.of<AddOdometerLogProvider>(
      context,
      listen: false,
    );
    return provider.dateController.text != (_initialValues['date'] ?? '') ||
        provider.vehicleController.text != (_initialValues['vehicle'] ?? '') ||
        provider.driverController.text != (_initialValues['driver'] ?? '') ||
        provider.odometerController.text != (_initialValues['odometer'] ?? '');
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
    if (_isSubmitting) return;
    final provider = Provider.of<AddOdometerLogProvider>(
      context,
      listen: false,
    );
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
      child: Consumer<AddOdometerLogProvider>(
        builder: (context, provider, _) {
          /// Tapping empty space doesn't unfocus a text field by default in
          /// Flutter — without this, a `MoboSearchDropdownField`/typeahead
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
                        ? "Edit Odometer Log"
                        : "Create Odometer Log",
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
                              createOdometerLogInfoCard(
                                isDarkTheme: isDarkTheme,
                                title: isEditMode
                                    ? "Edit Odometer Log"
                                    : "Add Odometer Log",
                                children: [
                                  MoboDateField(
                                    label: "Date",
                                    isRequired: true,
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
                                  MoboSearchDropdownField<VehicleItem>(
                                    label: "Vehicle",
                                    isRequired:
                                        true, // Validated in the provider
                                    hintText: "Search Vehicle",
                                    isDark: isDarkTheme,
                                    controller: provider.vehicleController,
                                    selectedItem: provider.selectedVehicle,
                                    displayText: (vehicle) =>
                                        vehicle.model.name,
                                    onChanged: (vehicle) {
                                      if (vehicle != null) {
                                        provider.selectVehicle(vehicle);
                                      }
                                    },
                                    remoteSearch: provider.searchVehicles,
                                    remoteSearchMore:
                                        provider.searchVehiclesMore,
                                    leadingIcon: HugeIcon(
                                      icon: HugeIcons.strokeRoundedCar05,
                                      color: isDarkTheme
                                          ? AllDesigns.whiteColor
                                          : AllDesigns.greyShade700Color,
                                    ),
                                    itemBuilder: (context, vehicle) {
                                      /// Current value reads in the brand colour.
                                      return MoboDropdownOptionTile(
                                        onTap: () =>
                                            provider.selectVehicle(vehicle),
                                        isSelected:
                                            provider.selectedVehicleId ==
                                            vehicle.id,
                                        leading: HugeIcon(
                                          icon: vehicle.vehicleType == 'car'
                                              ? HugeIcons.strokeRoundedCar05
                                              : HugeIcons
                                                    .strokeRoundedMotorbike01,
                                          color: isDarkTheme
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                        title: vehicle.model.name,
                                        subtitle:
                                            "Plate: ${vehicle.licensePlate}",
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 10),
                                  if (!provider.canChooseDriver)
                                    _vehicleDriver(provider, isDarkTheme)
                                  else
                                    MoboSearchDropdownField<drivers.Record>(
                                      label: "Driver",
                                      hintText: "Search Driver",
                                      isDark: isDarkTheme,
                                      controller: provider.driverController,
                                      selectedItem: provider.selectedDriver,
                                      displayText: (driver) =>
                                          driver.completeName ?? "-",
                                      onChanged: (driver) {
                                        if (driver != null) {
                                          provider.selectDriver(driver);
                                        }
                                      },
                                      remoteSearch: provider.searchDrivers,
                                      remoteSearchMore:
                                          provider.searchDriversMore,
                                      leadingIcon: HugeIcon(
                                        icon: HugeIcons.strokeRoundedUser,
                                        color: isDarkTheme
                                            ? AllDesigns.whiteColor
                                            : AllDesigns.greyShade700Color,
                                      ),
                                      itemBuilder: (context, driver) {
                                        Uint8List? imageBytes;

                                        if (driver.avatar128 != null &&
                                            driver.avatar128!.isNotEmpty) {
                                          try {
                                            imageBytes = base64Decode(
                                              driver.avatar128!,
                                            );
                                          } on FormatException {
                                            // Shown with the default icon.
                                          }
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
                                              provider.selectDriver(driver),
                                          isSelected:
                                              provider.selectedDriverId ==
                                              driver.id,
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
                                                ? const HugeIcon(
                                                    icon: HugeIcons
                                                        .strokeRoundedUser,
                                                    color: Colors.black87,
                                                  )
                                                : null,
                                          ),
                                          title: driver.completeName ?? "-",
                                          subtitle: driver.phone ?? "",
                                        );
                                      },
                                    ),
                                  const SizedBox(height: 10),
                                  MoboQuantityField(
                                    controller: provider.odometerController,
                                    label: "Odometer Value",
                                    hintText: "Enter odometer value",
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
                        child: ListenableBuilder(
                          listenable: Listenable.merge([
                            provider.dateController,
                            provider.vehicleController,
                            provider.driverController,
                            provider.odometerController,
                          ]),
                          builder: (context, _) {
                            /// Edit mode: stay disabled until something differs
                            /// from the loaded record.
                            final bool ready =
                                provider.canSave &&
                                (!isEditMode || _hasUnsavedChanges());
                            return MoboSubmitButton(
                              label: isEditMode
                                  ? "Update odometer log"
                                  : "Add odometer log",
                              loadingLabel: isEditMode
                                  ? "Updating..."
                                  : "Adding...",
                              isLoading:
                                  provider.isSaveLoading || _isSubmitting,
                              isReady: ready,
                              onPressed: ready
                                  ? () async {
                                      setState(() => _isSubmitting = true);
                                      try {
                                        final success = isEditMode
                                            ? await provider.updateOdometerLog()
                                            : await provider
                                                  .createOdometerLog();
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
                                                ? "Failed to update odometer log"
                                                : "Failed to add odometer log",
                                            message: reason,
                                          );
                                          return;
                                        }
                                        if (!context.mounted) return;
                                        final activityProvider = context
                                            .read<ActivityPageProvider>();
                                        final navigator = Navigator.of(context);

                                        /// Clear the form so the next "Add" opens
                                        /// fresh, show the Odometer tab, and refresh
                                        /// the list in the background — the screen
                                        /// closes immediately instead of waiting for
                                        /// the refetch.
                                        provider.resetData();
                                        activityProvider.setSelectedActivityLog(
                                          ActivityTabs.odometer,
                                        );
                                        activityProvider
                                            .fetchOdometerActivityDetails(
                                              resetPage: true,
                                            );

                                        navigator.pop();

                                        final rootContext = navigator.context;
                                        if (rootContext.mounted) {
                                          CustomSnackbar.showSuccess(
                                            rootContext,
                                            isEditMode
                                                ? "Odometer log updated successfully"
                                                : "Odometer log added successfully",
                                          );
                                        }
                                      } finally {
                                        if (mounted) {
                                          setState(() => _isSubmitting = false);
                                        }
                                      }
                                    }
                                  : null,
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

  /// The driver on servers where a reading only shows the vehicle's own, so
  /// it can't be chosen here.
  Widget _vehicleDriver(AddOdometerLogProvider provider, bool isDarkTheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: "Driver",
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: isDarkTheme ? Colors.white70 : const Color(0xFF7F7F7F),
          letterSpacing: 0,
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: provider.driverController,
          readOnly: true,
          enableInteractiveSelection: false,
          style: AppTheme.fieldValueStyle(
            isDarkTheme,
          ).copyWith(color: AppTheme.secondaryLabelColor(isDarkTheme)),
          decoration: InputDecoration(
            hintText: "Set by the selected vehicle",
            hintStyle: AppTheme.fieldHintStyle(isDarkTheme),
            filled: true,
            fillColor: AppTheme.inputFill(isDarkTheme),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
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
  Widget createOdometerLogInfoCard({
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
}
