import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:mobo_projects/core/utils/app_date.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:lottie/lottie.dart';
import 'package:mobo_projects/features/bottom_navigation_bar/bottom_navigation_bar_provider.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';

import 'package:mobo_projects/models/model_fetched_fleet_fuel_type_selections.dart';
import 'package:mobo_projects/features/dashboard/dashboard_provider.dart';
import 'package:mobo_projects/features/drivers/drivers_details_page.dart';
import 'package:mobo_projects/features/vehicles/vehicles_provider.dart';
import 'package:mobo_projects/features/vehicles_details/edit_vehicles_details_page.dart';
import 'package:mobo_projects/features/vehicles_details/fetch_fleet_manager.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import 'package:flutter_html/flutter_html.dart';
import '../../models/model_fleet_vehicle_details.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../shared/widgets/attachments/attachments_section.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/core/utils/responsive_utils.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_bool_field.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_select_field.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';

class VehiclesDetailsPage extends StatefulWidget {
  final int vehicleId;
  final Uint8List? imageBytes;

  VehiclesDetailsPage({
    super.key,
    required this.vehicleId,
    required this.imageBytes,
  });

  @override
  State<VehiclesDetailsPage> createState() => _VehiclesDetailsPageState();
}

class _VehiclesDetailsPageState extends State<VehiclesDetailsPage> {
  /// Maps a fleet vehicle state onto the §1 semantic palette. Each state keeps
  /// a distinct colour, but only from [StatusColors] — no raw Material shades.
  Color getVehicleStateColor(String state) {
    switch (state.toLowerCase().trim()) {
      case 'new request':

        /// New/draft-stage request.
        return StatusColors.orange;

      case 'to order':

        /// In progress.
        return StatusColors.blue;

      case 'ordered':

        /// Secondary in-progress state.
        return StatusColors.teal;

      case 'registered':

        /// Done.
        return StatusColors.green;

      case 'waitinglist':

        /// Blocked / exception.
        return StatusColors.red;

      default:
        return AllDesigns.appColor;
    }
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<VehiclesDetailsProvider>();
      provider.fetchVehicleDetails(widget.vehicleId);
      provider.loadFuelTypes();
    });
  }

  /// Sends the shell to the Activity tab, scoped to this vehicle, and closes
  /// this page so that tab is what the user lands on.
  void _openActivityTab(BuildContext context, int activityTabIndex) {
    context.read<BottomNavigationBarProvider>().openTab(
      FleetTabs.activity,
      activityTabIndex: activityTabIndex,
      vehicleId: widget.vehicleId,
    );
    Navigator.pop(context);
  }

  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return Consumer<VehiclesDetailsProvider>(
      builder: (context, provider, child) {
        /// Tapping empty space doesn't unfocus a text field by default in
        /// Flutter — without this, a `MoboSearchSelectField`/typeahead field
        /// left focused (and its suggestions list open, e.g. the inline Tax
        /// Info/Model Info edit fields) stays that way until something else
        /// explicitly takes focus, since nothing about tapping a bare
        /// background is inherently "a focus change."
        return GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Scaffold(
            appBar: AppBar(
              leadingWidth: 50,
              surfaceTintColor: Colors.transparent,
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              elevation: 0,
              automaticallyImplyLeading: false,
              leading: SizedBox(
                width: 36,
                height: 36,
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
                "Vehicles Details",
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.blackColor,
                ),
              ),

              actions: [
                buildIcon(
                  key: Key('edit_icon_key'),
                  icon: HugeIcons.strokeRoundedPencilEdit02,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade600Color,
                  size: 25,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => EditVehiclesDetailsPage(
                          vehicleId: widget.vehicleId,
                        ),
                      ),
                    );
                  },
                ),
                PopupMenuButton<String>(
                  key: const Key("popup_menu_key"),
                  color: isDarkTheme
                      ? AllDesigns.greyShade600Color
                      : AllDesigns.white,
                  icon: buildIcon(
                    size: 25,
                    color: isDarkTheme
                        ? AllDesigns.whiteColor
                        : AllDesigns.greyShade600Color,
                    icon: HugeIcons.strokeRoundedMoreVertical,
                  ),
                  onSelected: (String value) {
                    switch (value) {
                      case 'driversHistory':
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DriversDetailsPage(
                              showFromDrivers: true,
                              vehicleId: widget.vehicleId,
                            ),
                          ),
                        );
                        break;
                      case 'contracts':

                        /// Switch the shell this page was opened from, then pop
                        /// back onto it — pushing a second
                        /// [BottomNavigationBarPage] stacked an entire extra
                        /// shell, nav bar and all, on top of this detail page.
                        _openActivityTab(context, ActivityTabs.contract);
                        break;

                      case 'services':

                        /// Switch the shell this page was opened from, then pop
                        /// back onto it — pushing a second
                        /// [BottomNavigationBarPage] stacked an entire extra
                        /// shell, nav bar and all, on top of this detail page.
                        _openActivityTab(context, ActivityTabs.service);
                        break;

                      case 'odometer':

                        /// Switch the shell this page was opened from, then pop
                        /// back onto it — pushing a second
                        /// [BottomNavigationBarPage] stacked an entire extra
                        /// shell, nav bar and all, on top of this detail page.
                        _openActivityTab(context, ActivityTabs.odometer);
                        break;

                      case 'changeStage':
                        final provider = context
                            .read<VehiclesDetailsProvider>();
                        final currentVehicle =
                            provider.modelFleetVehicleDetails?.records.first;
                        _showChangeStageSheet(
                          context: context,
                          provider: provider,
                          currentStateId: currentVehicle?.state.id,
                          isDarkTheme: isDarkTheme,
                        );
                        break;
                    }
                  },

                  itemBuilder: (BuildContext context) => [
                    PopupMenuItem(
                      value: 'driversHistory',
                      child: _popupMenuItem(
                        icon: HugeIcons.strokeRoundedClock04,
                        text: 'Drivers History',
                        isDarkTheme: isDarkTheme,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'contracts',
                      child: _popupMenuItem(
                        icon: HugeIcons.strokeRoundedBook02,
                        text: 'Contracts',
                        isDarkTheme: isDarkTheme,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'services',
                      child: _popupMenuItem(
                        icon: HugeIcons.strokeRoundedConfiguration01,
                        text: 'Services',
                        isDarkTheme: isDarkTheme,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'odometer',
                      child: _popupMenuItem(
                        icon: HugeIcons.strokeRoundedDashboardSpeed02,
                        text: 'Odometer',
                        isDarkTheme: isDarkTheme,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'changeStage',
                      child: _popupMenuItem(
                        icon:
                            HugeIcons.strokeRoundedArrowDataTransferHorizontal,
                        text: 'Change Stage',
                        isDarkTheme: isDarkTheme,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            body: Padding(
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                child: ResponsiveUtils.constrainedContent(
                  context,
                  Consumer<VehiclesDetailsProvider>(
                    builder: (context, provider, child) {
                      if (provider.isVehicleDetailsLoading) {
                        return _buildVehicleDetailsShimmer(
                          context,
                          isDarkTheme,
                        );
                      }
                      if (!provider.isVehicleDetailsLoading &&
                          (provider.modelFleetVehicleDetails == null ||
                              provider
                                  .modelFleetVehicleDetails!
                                  .records
                                  .isEmpty)) {
                        return SizedBox(
                          height: MediaQuery.of(context).size.height * 0.7,
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                SizedBox(
                                  height: 120,
                                  width: 120,
                                  child: Lottie.asset(
                                    'assets/lotties/empty ghost.json',
                                    repeat: true,
                                    animate: true,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  "No Vehicle Details found",
                                  style: TextStyle(
                                    fontSize: 18,
                                    color: isDarkTheme
                                        ? Colors.white
                                        : AllDesigns.blackColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final vehicle =
                          provider.modelFleetVehicleDetails!.records.first;
                      final String vehicleType = provider.isCar
                          ? 'car'
                          : provider.isBike
                          ? 'bike'
                          : '';

                      return Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Column(
                          children: [
                            buildDetail1Container(
                              driver: vehicle?.driver?.name ?? "",
                              model: vehicle?.model?.name ?? "",
                              licensePlate: vehicle?.licensePlate ?? "",
                              vehicleType: vehicleType,
                              context: context,
                              chasisno: vehicle?.vinSn ?? "",
                              tags: provider?.vehicleTags ?? [],
                              provider: provider,
                              isDarkTheme: isDarkTheme,
                            ),
                            const SizedBox(height: 10),
                            buildDetail2Container(
                              vehicleType: vehicleType,
                              driverName: vehicle?.driver?.name ?? "",
                              state: vehicle?.state?.name ?? "",
                              mobilityCard: vehicle?.mobilityCard ?? "",
                              provider: provider,
                              assignedDate:
                                  vehicle?.nextAssignationDate.toString() ?? "",
                              futureDriver: vehicle?.futureDriver?.name ?? "",
                              cancellationDate:
                                  vehicle?.writeOffDate.toString() ?? "",
                              fleetManager: vehicle?.manager?.name ?? "",
                              lastOdometer: vehicle?.odometer.toString() ?? "",
                              odometerUnit: vehicle?.odometerUnit ?? "",
                              location: vehicle?.location ?? "",
                              orderDate: vehicle?.orderDate.toString() ?? "",
                              chassisNo: vehicle?.vinSn.toString() ?? "",
                              registrationDate:
                                  vehicle?.acquisitionDate.toString() ?? "",
                              category:
                                  vehicle?.category?.name.toString() ?? "",
                              isDarkTheme: isDarkTheme,
                            ),
                            const SizedBox(height: 15),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  buildWidgetVehicleDetailsLog(
                                    context: context,
                                    headText: "Tax Info",
                                    index: 0,
                                    isDarkTheme: isDarkTheme,
                                  ),
                                  buildWidgetVehicleDetailsLog(
                                    key: const Key(
                                      "test_case_switch_vehicleDetails_model_key",
                                    ),
                                    context: context,
                                    headText: "Model",
                                    index: 1,
                                    isDarkTheme: isDarkTheme,
                                  ),
                                  buildWidgetVehicleDetailsLog(
                                    key: const Key(
                                      "test_case_switch_vehicleDetails__notes_key",
                                    ),
                                    context: context,
                                    headText: "Note",
                                    index: 2,
                                    isDarkTheme: isDarkTheme,
                                  ),
                                  buildWidgetVehicleDetailsLog(
                                    context: context,
                                    headText: "Attachments",
                                    index: 3,
                                    isDarkTheme: isDarkTheme,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            buildBottomDetailsContainer(
                              context: context,
                              provider: provider,
                              isDarkTheme: isDarkTheme,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Bottom sheet listing the fleet Kanban stages (`fleet.vehicle.state`) —
  /// the mobile stand-in for dragging a card between Odoo's Kanban columns.
  /// Tapping a stage writes it immediately; there's no separate Apply step
  /// since this is a single pick, not a multi-field form (§19 applies that
  /// convention to filter/edit sheets, not single-choice pickers like this).
  void _showChangeStageSheet({
    required BuildContext context,
    required VehiclesDetailsProvider provider,
    required int? currentStateId,
    required bool isDarkTheme,
  }) {
    provider.fetchVehicleStates();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return SafeArea(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.6,
            ),
            decoration: BoxDecoration(
              color: isDarkTheme
                  ? AllDesigns.greyShade800Color
                  : Colors.grey[50],
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.lg),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDarkTheme ? Colors.grey[700] : Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Change Stage",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDarkTheme
                              ? AllDesigns.whiteColor
                              : AllDesigns.blackColor,
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.pop(sheetContext),
                        child: buildIcon(
                          icon: HugeIcons.strokeRoundedCancel01,
                          color: isDarkTheme
                              ? AllDesigns.whiteColor
                              : AllDesigns.greyShade700Color,
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Consumer<VehiclesDetailsProvider>(
                    builder: (_, sheetProvider, __) {
                      if (sheetProvider.isVehicleStateLoading) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      }

                      if (sheetProvider.vehicleStateError) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 24,
                          ),
                          child: Text(
                            "Couldn't load stages — tap the menu again to retry",
                            style: TextStyle(
                              color: StatusColors.red,
                              fontSize: 13,
                            ),
                          ),
                        );
                      }

                      final states =
                          sheetProvider.modelVehicleState?.records ?? [];

                      if (states.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: Text("No stages available")),
                        );
                      }

                      return ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(bottom: 12),
                        itemCount: states.length,
                        itemBuilder: (_, index) {
                          final item = states[index];
                          final bool isSelected = item.id == currentStateId;
                          final bool isUpdating =
                              sheetProvider.isVehicleStateUpdating;

                          return MoboDropdownOptionTile(
                            title: item.name,
                            isSelected: isSelected,
                            onTap: isSelected || isUpdating
                                ? () {}
                                : () async {
                                    final success = await sheetProvider
                                        .updateVehicleState(
                                          vehicleId: widget.vehicleId,
                                          newState: item,
                                        );
                                    Navigator.pop(sheetContext);
                                    if (!context.mounted) return;
                                    if (success) {
                                      CustomSnackbar.showSuccess(
                                        context,
                                        "Moved to ${item.name}",
                                      );
                                    } else {
                                      CustomSnackbar.showError(
                                        context,
                                        "Couldn't update the stage",
                                      );
                                    }
                                  },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _popupMenuItem({
    required List<List<dynamic>> icon,
    required String text,
    required bool isDarkTheme,
  }) {
    return Row(
      children: [
        IconTheme.merge(
          data: IconThemeData(color: Colors.black, size: 20),
          child: HugeIcon(
            icon: icon,
            size: 20,
            color: isDarkTheme
                ? AllDesigns.whiteColor
                : AllDesigns.greyShade800Color,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              color: isDarkTheme ? AllDesigns.whiteColor : Colors.black,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget buildDetail1Container({
    required String driver,
    required String model,
    required String licensePlate,
    required String chasisno,
    required BuildContext context,
    required List<TagItem> tags,
    required String? vehicleType,
    required VehiclesDetailsProvider provider,
    required bool isDarkTheme,
  }) {
    final size = MediaQuery.of(context).size;
    return MoboCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              buildText(
                licensePlate,
                fontSize: 18,
                color: AllDesigns.appColor,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
              buildText(
                model,
                fontSize: 18,
                color: isDarkTheme
                    ? AllDesigns.whiteColor
                    : AllDesigns.greyShade600Color,
                fontWeight: FontWeight.normal,
                letterSpacing: 0,
              ),
              Container(
                height: 100,
                width: 150,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  image: DecorationImage(
                    image: vehicleType == 'car'
                        ? AssetImageConvert.carImage
                        : vehicleType == 'bike'
                        ? AssetImageConvert.bikeImage
                        : AssetImageConvert.emptyImage,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              const SizedBox(width: 5),

              tags.isEmpty
                  ? Expanded(
                      child: buildText(
                        "No Tags",
                        fontSize: 12,
                        color: isDarkTheme
                            ? AllDesigns.red
                            : AllDesigns.greyShade600Color,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0,
                      ),
                    )
                  : Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: tags.map((tag) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryTint,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.md,
                                  ),
                                  border: Border.all(
                                    color: AppTheme.primaryColor.withOpacity(
                                      0.35,
                                    ),
                                    width: 1,
                                  ),
                                ),
                                child: buildText(
                                  tag.name,
                                  fontSize: 12,
                                  color: AppTheme.primaryColor,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
            ],
          ),
        ],
      ),
    );
  }

  Widget buildDetail2Container({
    required String driverName,
    required String state,
    required String mobilityCard,
    required String futureDriver,
    required String assignedDate,
    required String orderDate,
    required String registrationDate,
    required String cancellationDate,
    required String lastOdometer,
    required String fleetManager,
    required String odometerUnit,
    required String location,
    required String chassisNo,
    required VehiclesDetailsProvider provider,
    required bool isDarkTheme,
    required String category,
    required String vehicleType,
  }) {
    final formattedAssignedDate = provider.formatTextDate(assignedDate);
    final formattedOrderDate = provider.formatTextDate(orderDate);
    final formattedRegistrationDate = provider.formatTextDate(registrationDate);
    final formattedCancellationDate = provider.formatTextDate(cancellationDate);

    final bool isCar = vehicleType == 'car';
    final bool isBike = vehicleType == 'bike';
    final bool planToChange = isCar
        ? provider.planToChangeCar
        : provider.planToChangeBike;
    final String shortUnit = switch (odometerUnit.toLowerCase().trim()) {
      'kilometers' || 'kilometres' || 'kilometer' => 'km',
      'miles' || 'mile' => 'mi',
      final u => u,
    };
    final String odometerText = provider.displayValue(lastOdometer) == "-"
        ? "-"
        : '${provider.displayValue(lastOdometer)} $shortUnit'.trim();

    return MoboCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          /// Header: name + category, status badge on the right.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      driverName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    if (provider.displayValue(category) != "-")
                      Text(
                        provider.displayValue(category),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.secondaryLabelColor(isDarkTheme),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusColors.buildStatusBadge(
                state,
                isDark: isDarkTheme,
                label: state,
                color: getVehicleStateColor(state),
              ),
            ],
          ),
          const SizedBox(height: 14),

          /// Key figures as three small tiles.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _statTile("ODOMETER", odometerText, isDarkTheme),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _statTile(
                    "CHASSIS / VIN",
                    provider.displayValue(chassisNo),
                    isDarkTheme,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _statTile(
                    "LOCATION",
                    provider.displayValue(location),
                    isDarkTheme,
                  ),
                ),
              ],
            ),
          ),

          _sectionDivider(isDarkTheme),
          _sectionLabel("PERSONNEL & ASSIGNMENT", isDarkTheme),
          _personRow(
            label: "Driver",
            value: provider.displayValue(driverName),
            icon: HugeIcons.strokeRoundedUser,
            isDarkTheme: isDarkTheme,
            initialsFor: driverName,
          ),
          _personRow(
            label: "Future Driver",
            value: provider.displayValue(futureDriver),
            icon: HugeIcons.strokeRoundedUserMinus01,
            isDarkTheme: isDarkTheme,
            unassignedPill: true,
          ),
          _personRow(
            label: "Fleet Manager",
            value: provider.displayValue(fleetManager),
            icon: HugeIcons.strokeRoundedPrisonGuard,
            isDarkTheme: isDarkTheme,
            unassignedPill: true,
          ),
          _personRow(
            label: "Assignment Date",
            value: provider.displayValue(formattedAssignedDate),
            icon: HugeIcons.strokeRoundedCalendar03,
            isDarkTheme: isDarkTheme,
          ),

          /// "Plan to change" is shown as a plain Yes / No badge — it is
          /// read-only here, so a toggle would only suggest it can be flipped.
          if (isCar || isBike) ...[
            _sectionDivider(isDarkTheme),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.inputFill(isDarkTheme),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isCar ? "Plan To Change Car" : "Plan To Change Bike",
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.valueColor(isDarkTheme),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "Flag vehicle for upcoming renewal",
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.secondaryLabelColor(isDarkTheme),
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusColors.buildStatusBadge(
                    planToChange ? "Yes" : "No",
                    isDark: isDarkTheme,
                    label: planToChange ? "Yes" : "No",
                    color: planToChange
                        ? StatusColors.green
                        : StatusColors.grey,
                  ),
                ],
              ),
            ),
          ],

          _sectionDivider(isDarkTheme),
          _sectionLabel("LIFECYCLE DATES", isDarkTheme),
          _plainRow(
            "Registration Date",
            provider.displayValue(formattedRegistrationDate),
            isDarkTheme,
          ),
          _plainRow(
            "Order Date",
            provider.displayValue(formattedOrderDate),
            isDarkTheme,
          ),
          _plainRow(
            "Cancellation Date",
            provider.displayValue(formattedCancellationDate),
            isDarkTheme,
          ),
        ],
      ),
    );
  }

  /// Sections are separated by whitespace only — no divider lines.
  Widget _sectionDivider(bool isDarkTheme) => const SizedBox(height: 22);

  /// Small uppercase caption above a group of rows.
  Widget _sectionLabel(String text, bool isDarkTheme) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: AppTheme.secondaryLabelColor(isDarkTheme),
      ),
    ),
  );

  /// Key-figure tile: tiny caption over a bold value, on the input-fill grey.
  Widget _statTile(String caption, String value, bool isDarkTheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.inputFill(isDarkTheme),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: AppTheme.secondaryLabelColor(isDarkTheme),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              height: 1.25,
              fontWeight: FontWeight.bold,
              color: AppTheme.valueColor(isDarkTheme),
            ),
          ),
        ],
      ),
    );
  }

  /// Row with a tinted 30px leading circle (initials for a named driver,
  /// otherwise an icon), a label, and the value — or an "Unassigned" pill.
  Widget _personRow({
    required String label,
    required String value,
    required List<List<dynamic>> icon,
    required bool isDarkTheme,
    String? initialsFor,
    bool unassignedPill = false,
  }) {
    final bool empty = value == "-";
    final String? initials =
        (initialsFor != null && initialsFor.trim().isNotEmpty)
        ? initialsFor
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((w) => w[0].toUpperCase())
              .join()
        : null;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: initials != null && !empty
                  ? AppTheme.primaryColor
                  : AppTheme.primaryColor.withValues(alpha: 0.1),
            ),
            child: initials != null && !empty
                ? Text(
                    initials,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  )
                : buildIcon(icon: icon, color: AppTheme.primaryColor, size: 16),
          ),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppTheme.secondaryLabelColor(isDarkTheme),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: empty && unassignedPill
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.inputFill(isDarkTheme),
                        borderRadius: BorderRadius.circular(AppRadius.badge),
                      ),
                      child: Text(
                        "Unassigned",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          fontStyle: FontStyle.italic,
                          color: AppTheme.secondaryLabelColor(isDarkTheme),
                        ),
                      ),
                    )
                  : Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.valueColor(isDarkTheme),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// Plain label / value row (no icon) for the lifecycle dates.
  Widget _plainRow(String label, String value, bool isDarkTheme) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 34),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppTheme.secondaryLabelColor(isDarkTheme),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.valueColor(isDarkTheme),
              ),
            ),
          ),
        ],
      ),
    );
  }

  buildRowWidget({
    required String? keyText,
    required String? valueText,
    required List<List<dynamic>> icon,
    required bool isDarkTheme,
  }) {
    return Row(
      children: [
        Row(
          children: [
            buildIcon(
              icon: icon,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade700Color,
              size: 15,
            ),
            const SizedBox(width: 8),
            buildText(
              keyText.toString(),
              fontSize: 13,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade600Color,
              fontWeight: FontWeight.w400,
              letterSpacing: 0,
            ),
          ],
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            valueText ?? "-",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 13,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.blackColor,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoRow({
    required List<List<dynamic>> icon,
    required String text,
    required bool isDarkTheme,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        buildIcon(
          icon: icon,
          onTap: null,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade700Color,
          size: 20,
        ),
        Expanded(
          child: buildText(
            color: isDarkTheme ? AllDesigns.whiteColor : AllDesigns.blackColor,
            text,
            fontSize: 12,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _doubleInfoRow({required Widget left, required Widget right}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        Expanded(child: right),
      ],
    );
  }

  Widget buildBottomDetailsContainer({
    required BuildContext context,
    required VehiclesDetailsProvider provider,
    required bool isDarkTheme,
  }) {
    final size = MediaQuery.of(context).size;
    return SizedBox(
      width: size.width,
      height: size.height * 0.5,
      child: MoboCard(
        margin: EdgeInsets.zero,

        /// The Attachments tab lays out its own header/divider/panel
        /// padding edge to edge, so the card adds none for it.
        padding: provider.selectedVehicleDetailsIndex == 3
            ? EdgeInsets.zero
            : const EdgeInsets.fromLTRB(20, 10, 20, 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: provider.selectedVehicleDetailsIndex == 3
                    ? EdgeInsets.zero
                    : const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    /// Fixed above the scrollable content below (not inside
                    /// it) so it stays visible — and at a consistent
                    /// position across all three tabs that have one —
                    /// instead of scrolling away with whichever tab's
                    /// fields happen to be tall enough to scroll. Hidden on
                    /// the Attachments tab, which already has its own "+"
                    /// action in its own header.
                    if (provider.selectedVehicleDetailsIndex != 3) ...[
                      _buildTabEditIcon(
                        provider: provider,
                        isDarkTheme: isDarkTheme,
                      ),
                      const SizedBox(height: 8),
                    ],
                    Expanded(
                      child: _buildSelectedContent(
                        provider.selectedVehicleDetailsIndex,
                        isDarkTheme,
                        provider,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (provider.isTaxInfoEdit ||
                provider.isModelInfoEdit ||
                provider.isNotesInfoEdit) ...[
              const SizedBox(height: 10),
              GestureDetector(
                onTap: provider.isVehiclesDetailsUpdating
                    ? null
                    : () async {
                        final vehiclesProvider = context
                            .read<VehiclesProvider>();
                        final dashboardProvider = context
                            .read<DashboardProvider>();

                        final bool success = await provider
                            .updateVehicleDetails();
                        if (!mounted) return;
                        if (success) {
                          await vehiclesProvider.fetchVehicles(domain: []);

                          Navigator.of(context).pop(true);

                          CustomSnackbar.showSuccess(
                            context,
                            "Vehicle updated successfully",
                          );
                          await dashboardProvider.refreshDashboard(context);
                        } else {
                          final reason = provider.saveErrorMessage;
                          CustomSnackbar.showError(
                            context,
                            reason == null
                                ? "Vehicle update failed"
                                : "Vehicle update failed: $reason",
                          );
                        }
                        if (success) provider.editClearFunction();
                        provider.closeAllDropdowns();
                      },
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: provider.isVehiclesDetailsUpdating
                        ? AllDesigns.greyShade300Color
                        : AllDesigns.appColor,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (provider.isVehiclesDetailsUpdating) ...[
                        LoadingAnimationWidget.staggeredDotsWave(
                          color: AllDesigns.whiteColor,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        buildText(
                          "Updating...",
                          fontSize: 16,
                          color: AllDesigns.whiteColor,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0,
                        ),
                      ] else ...[
                        buildIcon(
                          icon: HugeIcons.strokeRoundedFileAdd,
                          color: provider.isVehiclesDetailsUpdating
                              ? AllDesigns.black54
                              : AllDesigns.whiteColor,
                          size: 25,
                        ),
                        const SizedBox(width: 8),
                        buildText(
                          "Update",
                          fontSize: 20,
                          color: provider.isVehiclesDetailsUpdating
                              ? AllDesigns.greyShade700Color
                              : AllDesigns.whiteColor,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget buildWidgetVehicleDetailsLog({
    Key? key,
    required BuildContext context,
    required String? headText,
    required int index,
    required bool isDarkTheme,
  }) {
    final provider = context.watch<VehiclesDetailsProvider>();
    final bool isSelected = provider.selectedVehicleDetailsIndex == index;
    return InkWell(
      onTap: () => provider.setSelectedVehicleDetailsLog(index),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Container(
        key: key,
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 15),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDarkTheme ? AllDesigns.whiteColor : AllDesigns.blackColor)
              : AppTheme.surface(isDarkTheme),
          borderRadius: BorderRadius.circular(AppRadius.md),
          boxShadow: AppShadows.card,
        ),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 100),
          child: buildText(
            headText ?? "",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            color: isSelected
                ? (isDarkTheme ? AllDesigns.blackColor : AllDesigns.whiteColor)
                : AppTheme.valueColor(isDarkTheme),
            fontWeight: FontWeight.w600,
            fontSize: 14,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedContent(
    int index,
    bool isDarkTheme,
    VehiclesDetailsProvider provider,
  ) {
    switch (index) {
      case 0:
        return _buildTaxInfoWidget(isDarkTheme: isDarkTheme);
      case 1:
        return _buildModelWidget(isDarkTheme: isDarkTheme, provider: provider);
      case 2:
        return _buildNotesWidget(isDarkTheme: isDarkTheme);
      case 3:
        return SingleChildScrollView(
          child: AttachmentsSection(
            resModel: 'fleet.vehicle',
            resId: widget.vehicleId,
            isDarkTheme: isDarkTheme,
            embedded: true,
          ),
        );
      default:
        return Container();
    }
  }

  /// The pencil toggle for whichever of Tax Info/Model/Note is active —
  /// pulled out of each tab's own content so it can render once, fixed
  /// above the scrollable content in [buildBottomDetailsContainer], instead
  /// of being duplicated per tab and scrolling away with the fields.
  Widget _buildTabEditIcon({
    required VehiclesDetailsProvider provider,
    required bool isDarkTheme,
  }) {
    final bool isEdit;
    final VoidCallback onTap;
    switch (provider.selectedVehicleDetailsIndex) {
      case 1:
        isEdit = provider.isModelInfoEdit;
        onTap = provider.toggleModelInfoEdit;
      case 2:
        isEdit = provider.isNotesInfoEdit;
        onTap = () {
          if (!provider.isNotesInfoEdit) {
            provider.vehicleDetailsNotes.text = provider.stripHtmlTags(
              provider.vehicleDetailsNotes.text,
            );
          }
          provider.toggleNotesInfoEdit();
        };
      default:
        isEdit = provider.isTaxInfoEdit;
        onTap = provider.toggleTaxInfoEditMode;
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        buildIcon(
          key: const Key('edit_tax_info_icon'),
          onTap: onTap,
          icon: HugeIcons.strokeRoundedPencilEdit02,
          color: isEdit
              ? AllDesigns.appColor
              : isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.blackColor,
          size: 25,
        ),
      ],
    );
  }

  Widget _buildTaxInfoWidget({required bool isDarkTheme}) {
    final provider = Provider.of<VehiclesDetailsProvider>(
      context,
      listen: false,
    );
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          buildTextData(
            "FISCALITY",
            fontWeight: FontWeight.w700,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 10),
          buildTextData(
            "Horse Power Taxation",
            fontWeight: FontWeight.w300,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 10),
          buildTextFormField(
            controller: provider.horsePowerTaxationController,
            readOnly: !provider.isTaxInfoEdit,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 15),
          buildTextData(
            "CONTRACT",
            fontWeight: FontWeight.w700,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 10),
          _widgetVehiclesDatePicker(
            readonly: !provider.isTaxInfoEdit,
            provider: provider,
            text: "First Contract Date",
            controller: provider.firstContractDateController,
            isDarkTheme: isDarkTheme,
          ),

          const SizedBox(height: 10),
          buildTextData(
            "Catalog Value (VAT Incl.)",
            fontWeight: FontWeight.w300,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 10),
          buildTextFormField(
            controller: provider.catalogValueController,
            readOnly: !provider.isTaxInfoEdit,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 10),
          buildTextData(
            "Purchase Value",
            fontWeight: FontWeight.w300,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 10),
          buildTextFormField(
            controller: provider.purchaseValueController,
            readOnly: !provider.isTaxInfoEdit,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 10),
          buildTextData(
            "Residual Value",
            fontWeight: FontWeight.w300,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 10),
          buildTextFormField(
            controller: provider.residualValueController,
            readOnly: !provider.isTaxInfoEdit,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildModelWidget({
    required bool isDarkTheme,
    required VehiclesDetailsProvider provider,
  }) {
    return SingleChildScrollView(
      key: Key("test_case_model_widget_key"),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          buildTextData(
            "MODEL",
            fontWeight: FontWeight.w700,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 10),
          MoboSearchSelectField<int>(
            subText: "Model Year",
            leadingIcon: HugeIcons.strokeRoundedCalendar01,
            controller: provider.modelYearController,
            hintText: "Select Year",
            dropdownIcon: HugeIcons.strokeRoundedArrowDown01,
            showDropdown:
                provider.showYearDropdown &&
                provider.isModelInfoEdit &&
                provider.modelYearController.text.trim().isEmpty,
            isLoading: false,
            items: provider.filteredYears,
            titleBuilder: (year) => year.toString(),
            onSearch: provider.filterYears,
            onFieldTap: provider.toggleYearDropdown,
            onItemTap: provider.selectYear,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 10),
          buildTextData(
            "Color",
            fontWeight: FontWeight.w300,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 10),
          buildTextFormField(
            controller: provider.modelColorController,
            readOnly: !provider.isModelInfoEdit,
          ),
          const SizedBox(height: 10),
          if (provider.isCar) ...[
            buildTextData(
              "Seating Capacity",
              fontWeight: FontWeight.w300,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 10),
            buildTextFormField(
              controller: provider.modelSeatingCapacityController,
              readOnly: !provider.isModelInfoEdit,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 10),
            buildTextData(
              "Number of Doors",
              fontWeight: FontWeight.w300,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 10),
            buildTextFormField(
              controller: provider.modelNoOfDoorsController,
              readOnly: !provider.isModelInfoEdit,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            MoboBoolField(
              label: "Trailer Hitch",
              value: provider.isChecked,
              onChanged: (v) => provider.trailerHitchedToggle(v),
            ),
            const SizedBox(height: 15),
            buildTextData(
              "ENGINE",
              fontWeight: FontWeight.w700,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 10),
            MoboSearchSelectField<FuelTypeSelectionItem>(
              subText: "Fuel Type",
              controller: provider.engineFuelTypeController,
              hintText: "",
              dropdownIcon: HugeIcons.strokeRoundedArrowDown01,
              showDropdown:
                  provider.showFuelTypeDropdown &&
                  provider.isModelInfoEdit &&
                  provider.engineFuelTypeController.text.trim().isEmpty,
              isLoading: provider.isFuelTypeLoading,
              items: provider.filteredFuelTypes,
              titleBuilder: (item) => item.label,
              onSearch: provider.filterFuelTypes,
              onFieldTap: provider.toggleFuelTypeDropdown,
              onItemTap: provider.selectFuelType,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 5),
            MoboSearchSelectField<TransmissionTypeSelectionItem>(
              subText: "Transmission Type",
              controller: provider.engineTransmissionController,
              hintText: "",
              dropdownIcon: HugeIcons.strokeRoundedArrowDown01,
              showDropdown:
                  provider.showTransmissionDropDown &&
                  provider.isModelInfoEdit &&
                  provider.engineTransmissionController.text.trim().isEmpty,
              isLoading: provider.isTransmissionTypeLoading,
              items: provider.filteredTransmissionTypes,
              titleBuilder: (item) => item.label,
              onSearch: provider.filterTransmissionTypes,
              onFieldTap: provider.toggleTransmissionTypeDropDown,
              onItemTap: provider.selectTransmissionType,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 10),
            buildTextData(
              "Power",
              fontWeight: FontWeight.w300,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 10),
            buildTextFormField(
              controller: provider.enginePowerController,
              readOnly: !provider.isModelInfoEdit,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),

            /// Odoo only grew `vehicle_range` in 18, so on a 17 database this
            /// field has no value to show and nowhere to save to — hide it
            /// rather than offer an input that silently goes nowhere.
            if (provider.supportsVehicleRange) ...[
              const SizedBox(height: 10),
              buildTextData(
                "Range",
                fontWeight: FontWeight.w300,
                isDarkTheme: isDarkTheme,
              ),
              const SizedBox(height: 10),
              buildTextFormField(
                controller: provider.engineRangeController,
                readOnly: !provider.isModelInfoEdit,
              ),
            ],
            const SizedBox(height: 10),
            buildTextData(
              "CO₂ Emissions",
              fontWeight: FontWeight.w300,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 10),
            buildTextFormField(
              controller: provider.engineC02EmissionController,
              readOnly: !provider.isModelInfoEdit,
            ),
            const SizedBox(height: 10),
            buildTextData(
              "Emission Standard",
              fontWeight: FontWeight.w300,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 10),
            buildTextFormField(
              controller: provider.engineEmissionStandardController,
              readOnly: !provider.isModelInfoEdit,
            ),
          ],
          const SizedBox(height: 15),
          if (provider.isBike) ...[
            MoboSearchSelectField<BikeFrameTypeItem>(
              subText: "Bike Frame Type",
              controller: provider.bikeFrameTypeController,
              hintText: "Select Frame Type",
              dropdownIcon: HugeIcons.strokeRoundedArrowDown01,
              showDropdown:
                  provider.showBikeFrameTypeDropdown &&
                  provider.isModelInfoEdit &&
                  provider.bikeFrameTypeController.text.trim().isEmpty,
              isLoading: provider.isBikeFrameTypeLoading,
              items: provider.filteredBikeFrameTypes,
              titleBuilder: (item) => item.label,
              onSearch: provider.filterBikeFrameTypes,
              onFieldTap: provider.toggleBikeFrameTypeDropdown,
              onItemTap: provider.selectBikeFrameType,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 10),
            buildTextData(
              "Frame Size (cm)",
              fontWeight: FontWeight.w300,
              isDarkTheme: isDarkTheme,
            ),
            const SizedBox(height: 10),
            buildTextFormField(
              controller: provider.bikeFrameSizeController,
              readOnly: !provider.isModelInfoEdit,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),

            const SizedBox(height: 10),

            MoboBoolField(
              label: "Electric Assistance",
              value: provider.hasElectricAssistance,
              onChanged: provider.isModelInfoEdit
                  ? (v) => provider.toggleElectricAssistance(v)
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNotesWidget({required bool isDarkTheme}) {
    final provider = Provider.of<VehiclesDetailsProvider>(
      context,
      listen: false,
    );

    final String notes = provider.vehicleDetailsNotes.text.trim();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (provider.isNotesInfoEdit)
            buildTextFormField(
              controller: provider.vehicleDetailsNotes,
              maxLines: 6,
            )
          else
            notes.isEmpty
                ? buildText(
                    "No notes available",
                    fontSize: 14,
                    color: isDarkTheme
                        ? AllDesigns.whiteColor
                        : AllDesigns.greyShade600Color,
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      return SizedBox(
                        width: constraints.maxWidth,
                        child: Html(
                          data: notes,
                          style: {
                            "body": Style(
                              margin: Margins.zero,
                              padding: HtmlPaddings.zero,
                              fontSize: FontSize(14),
                              color: AllDesigns.blackColor,
                            ),
                          },
                        ),
                      );
                    },
                  ),
        ],
      ),
    );
  }

  Widget buildTextFormField({
    required TextEditingController controller,
    bool readOnly = false,
    int? maxLines,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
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

  Widget _widgetVehiclesDatePicker({
    required TextEditingController controller,
    required VehiclesDetailsProvider provider,
    String? text,
    required bool readonly,
    required bool isDarkTheme,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text.toString(),
          fontSize: 14,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade500Color,
          fontWeight: FontWeight.w500,
          letterSpacing: 1,
        ),
        const SizedBox(height: 10),

        /// The controller keeps Odoo's ISO `yyyy-MM-dd` (it's what gets saved);
        /// only the text shown is `dd/MM/yyyy`. The key rebuilds the field
        /// whenever the underlying value changes.
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => TextFormField(
            key: ValueKey('date_${controller.text}'),
            initialValue: AppDate.fromString(controller.text, empty: ''),
            readOnly: true,
            onTap: () {
              !readonly ? provider.chooseDate(context, controller) : null;
            },
            style: AppTheme.fieldValueStyle(isDarkTheme),
            decoration: InputDecoration(
              prefixIcon: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: buildIcon(
                  icon: HugeIcons.strokeRoundedCalendar03,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade700Color,
                  size: 25,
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
  }) {
    return Text(
      text,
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
    String text, {
    FontWeight fontWeight = FontWeight.w400,
    required bool isDarkTheme,
  }) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: fontWeight,
        color: isDarkTheme ? AllDesigns.whiteColor : AllDesigns.blackColor,
        letterSpacing: 1,
      ),
    );
  }

  Widget buildIcon({
    required List<List<dynamic>> icon,
    required Color color,
    required double size,
    VoidCallback? onTap,
    Key? key,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(30),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: HugeIcon(icon: icon, size: size, color: color, key: key),
      ),
    );
  }

  Widget _buildVehicleDetailsShimmer(BuildContext context, bool isDarkTheme) {
    final size = MediaQuery.of(context).size;
    final baseColor = isDarkTheme
        ? AllDesigns.greyShade800Color
        : Colors.grey.shade300;

    final highlightColor = isDarkTheme
        ? AllDesigns.greyShade700Color
        : Colors.grey.shade100;

    final cardColor = isDarkTheme ? AllDesigns.greyShade800Color : Colors.white;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          _shimmerCard(
            height: 260,
            cardColor: cardColor,
            baseColor: baseColor,
            highlightColor: highlightColor,
            child: Column(
              children: [
                _shimmerLine(width: 120, height: 18),
                const SizedBox(height: 8),
                _shimmerLine(width: 160, height: 16),
                const SizedBox(height: 16),
                _shimmerBox(width: 150, height: 100),
                const SizedBox(height: 20),
                Row(
                  children: [
                    _shimmerLine(width: 50),
                    const SizedBox(width: 10),
                    Expanded(child: _shimmerLine()),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          _shimmerCard(
            cardColor: cardColor,
            baseColor: baseColor,
            highlightColor: highlightColor,
            height: 320,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _shimmerLine(width: 180, height: 20),
                const SizedBox(height: 16),
                _shimmerInfoRow(),
                _shimmerInfoRow(),
                _shimmerInfoRow(),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: _shimmerLine()),
                    const SizedBox(width: 16),
                    Expanded(child: _shimmerLine()),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _shimmerLine()),
                    const SizedBox(width: 16),
                    Expanded(child: _shimmerLine()),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          _shimmerCard(
            height: size.height * 0.5,
            baseColor: baseColor,
            highlightColor: highlightColor,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _shimmerPill(),
                    const SizedBox(width: 10),
                    _shimmerPill(),
                    const SizedBox(width: 10),
                    _shimmerPill(),
                  ],
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: Column(
                    children: List.generate(
                      6,
                      (_) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _shimmerLine(height: 16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            cardColor: cardColor,
          ),
        ],
      ),
    );
  }

  Widget _shimmerCard({
    required double height,
    required Widget child,
    required Color cardColor,
    required Color baseColor,
    required Color highlightColor,
  }) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
      ),

      /// Shimmer wraps only this card's own bone shapes, not the card
      /// container itself — the card keeps its real (dark-mode-aware)
      /// background so it reads as "a card full of grey placeholder
      /// shapes" instead of one flat block, which is what happens in light
      /// mode when the card's own white background and the bone shapes'
      /// white fill share the same color inside a single shimmer mask.
      child: Shimmer.fromColors(
        baseColor: baseColor,
        highlightColor: highlightColor,
        child: child,
      ),
    );
  }

  Widget _shimmerLine({double width = double.infinity, double height = 14}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }

  Widget _shimmerBox({required double width, required double height}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }

  Widget _shimmerInfoRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          _shimmerBox(width: 22, height: 22),
          const SizedBox(width: 8),
          Expanded(child: _shimmerLine()),
        ],
      ),
    );
  }

  Widget _shimmerPill() {
    return Container(
      width: 90,
      height: 36,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }
}
