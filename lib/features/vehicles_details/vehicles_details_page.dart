import 'package:mobo_projects/shared/widgets/cards/shadow_bleed.dart';
import 'package:mobo_projects/features/vehicles_details/change_stage_sheet.dart';
import 'package:mobo_projects/features/activity/vehicle_activity_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:lottie/lottie.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';

import 'package:mobo_projects/features/drivers/drivers_details_page.dart';
import 'package:mobo_projects/features/vehicles_details/edit_vehicles_details_page.dart';
import 'package:mobo_projects/features/vehicles_details/vehicle_form_values.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import '../../models/model_fleet_vehicle_details.dart';
import 'vehicle_info_tab_content.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/core/utils/responsive_utils.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';
import 'package:mobo_projects/shared/widgets/empty_state.dart';

/// Everything about one vehicle: details, costs, logs and attachments.
class VehiclesDetailsPage extends StatefulWidget {
  final int vehicleId;
  final Uint8List? imageBytes;

  const VehiclesDetailsPage({
    super.key,
    required this.vehicleId,
    required this.imageBytes,
  });

  @override
  State<VehiclesDetailsPage> createState() => _VehiclesDetailsPageState();
}

class _VehiclesDetailsPageState extends State<VehiclesDetailsPage> {
  /// Maps a fleet vehicle state onto the semantic palette. Each state keeps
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
      if (!mounted) return;
      final provider = context.read<VehiclesDetailsProvider>();
      provider.fetchVehicleDetails(widget.vehicleId);
      provider.loadFuelTypes();
      provider.loadTransmissionTypes();
    });
  }

  /// Opens the Activity log [activityTabIndex] scoped to this vehicle as its
  /// own route on top of this page, so Back returns here instead of leaving
  /// the user on the home shell (where Back would close the app).
  void _openActivityTab(BuildContext context, int activityTabIndex) {
    final records = context
        .read<VehiclesDetailsProvider>()
        .modelFleetVehicleDetails
        ?.records;
    final plate = (records != null && records.isNotEmpty)
        ? records.first.licensePlate
        : null;
    VehicleActivityPage.open(
      context,
      vehicleId: widget.vehicleId,
      activityTabIndex: activityTabIndex,
      vehicleLabel: plate?.toString(),
    );
  }

  @override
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
                    final detailsProvider = context
                        .read<VehiclesDetailsProvider>();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => EditVehiclesDetailsPage(
                          vehicleId: widget.vehicleId,
                        ),
                      ),
                    ).then((_) {
                      /// Show whatever the edit screen just saved.
                      if (mounted) {
                        detailsProvider.fetchVehicleDetails(widget.vehicleId);
                      }
                    });
                  },
                ),
                PopupMenuButton<String>(
                  key: const Key("popup_menu_key"),
                  color: isDarkTheme
                      ? AppTheme.darkPopupSurface
                      : AllDesigns.white,
                  position: PopupMenuPosition.under,
                  icon: Icon(
                    Icons.more_vert,
                    size: 24,
                    color: isDarkTheme
                        ? AllDesigns.whiteColor
                        : AllDesigns.greyShade600Color,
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
                        _openActivityTab(context, ActivityTabs.contract);
                        break;

                      case 'fuel':
                        _openActivityTab(context, ActivityTabs.fuel);
                        break;

                      case 'services':
                        _openActivityTab(context, ActivityTabs.service);
                        break;

                      case 'odometer':
                        _openActivityTab(context, ActivityTabs.odometer);
                        break;

                      case 'changeStage':
                        final provider = context
                            .read<VehiclesDetailsProvider>();
                        final records =
                            provider.modelFleetVehicleDetails?.records;

                        /// Nothing to move while the vehicle isn't loaded.
                        if (records == null || records.isEmpty) break;
                        ChangeStageSheet.show(
                          context,
                          vehicleId: widget.vehicleId,
                          currentStateId: records.first.state.id,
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
                      value: 'fuel',
                      child: _popupMenuItem(
                        icon: HugeIcons.strokeRoundedFuelStation,
                        text: 'Fuel',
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
                      /// Until the load starts, the provider still holds the
                      /// vehicle that was opened before.
                      if (provider.isVehicleDetailsLoading ||
                          provider.vehicleId != widget.vehicleId) {
                        return _buildVehicleDetailsShimmer(
                          context,
                          isDarkTheme,
                        );
                      }
                      final error = provider.detailsError;
                      if (error != null) {
                        return EmptyState(
                          title: "Couldn't load this vehicle",
                          subtitle: error,
                          lottieAsset: 'assets/lotties/empty ghost.json',
                          actionLabel: 'Retry',
                          onAction: () =>
                              provider.fetchVehicleDetails(widget.vehicleId),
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
                                  height: 200,
                                  width: 200,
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

                      final detail1 = buildDetail1Container(
                        driver: vehicle.driver.name,
                        model: vehicle.model.name,
                        licensePlate: vehicle.licensePlate,
                        vehicleType: vehicleType,
                        context: context,
                        chasisno: vehicle.vinSn,
                        tags: provider.vehicleTags,
                        provider: provider,
                        isDarkTheme: isDarkTheme,
                      );
                      final detail2 = buildDetail2Container(
                        vehicleType: vehicleType,
                        driverName: vehicle.driver.name,
                        state: vehicle.state.name,
                        mobilityCard: vehicle.mobilityCard,
                        provider: provider,
                        assignedDate: vehicle.nextAssignationDate.toString(),
                        futureDriver: vehicle.futureDriver.name,
                        cancellationDate: vehicle.writeOffDate.toString(),
                        fleetManager: vehicle.manager.name,
                        lastOdometer: plainNumber(vehicle.odometer),
                        odometerUnit: vehicle.odometerUnit,
                        location: vehicle.location,
                        orderDate: vehicle.orderDate.toString(),
                        chassisNo: vehicle.vinSn,
                        registrationDate: vehicle.acquisitionDate.toString(),
                        category: vehicle.category.name,
                        isDarkTheme: isDarkTheme,
                      );

                      if (MediaQuery.orientationOf(context) ==
                          Orientation.landscape) {
                        return _buildLandscapeBody(
                          context: context,
                          provider: provider,
                          isDarkTheme: isDarkTheme,
                          detail1: detail1,
                          detail2: detail2,
                        );
                      }

                      return Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Column(
                          children: [
                            detail1,
                            const SizedBox(height: 10),
                            detail2,

                            /// Gaps trimmed by what the tab row's shadow room
                            /// adds, so the spacing is unchanged.
                            const SizedBox(height: 9),
                            _buildTabsRow(context, isDarkTheme),
                            const SizedBox(height: 0),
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
    return MoboCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
      child: SizedBox(
        width: double.infinity,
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
                      /// The vehicle's own picture from Odoo; the stock
                      /// car/bike artwork only when the record has none.
                      image: provider.vehicleImageBytes != null
                          ? MemoryImage(provider.vehicleImageBytes!)
                          : vehicleType == 'car'
                          ? AssetImageConvert.carImage
                          : vehicleType == 'bike'
                          ? AssetImageConvert.bikeImage
                          : AssetImageConvert.emptyImage,
                      fit: provider.vehicleImageBytes != null
                          ? BoxFit.contain
                          : BoxFit.cover,
                    ),
                  ),
                ),
              ],
            ),

            /// No tags → nothing at all (no "No Tags" text, no spacer).
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  const SizedBox(width: 5),

                  Expanded(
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
                                color: isDarkTheme
                                    ? AppTheme.primaryColor
                                    : AppTheme.primaryTint,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                                border: Border.all(
                                  color: isDarkTheme
                                      ? AppTheme.primaryColor
                                      : AppTheme.primaryColor.withValues(
                                          alpha: 0.35,
                                        ),
                                  width: 1,
                                ),
                              ),
                              child: buildText(
                                tag.name,
                                fontSize: 12,
                                color: isDarkTheme
                                    ? Colors.white
                                    : AppTheme.primaryColor,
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
          ],
        ),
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
          if (provider.supportsOrderDate)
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
        fontSize: 13,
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
              fontSize: 12,
              height: 1.25,
              fontWeight: FontWeight.w600,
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
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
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
                  : buildIcon(
                      icon: icon,
                      color: AppTheme.primaryColor,
                      size: 16,
                    ),
            ),
            const SizedBox(width: 12),

            /// A non-flex label, like [_plainRow]: wrapped in `Flexible` it split
            /// the spare width evenly with the value's `Expanded`, and since the
            /// label never used its half, every row stopped short of the right
            /// edge (the shorter the label, the bigger the gap). Capped at half
            /// the row so a narrow screen or large text size shortens it with an
            /// ellipsis instead of overflowing.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.5),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.secondaryLabelColor(isDarkTheme),
                ),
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
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.valueColor(isDarkTheme),
                        ),
                      ),
              ),
            ),
          ],
        ),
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
              fontSize: 13,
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
                fontSize: 13,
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

  /// The Tax Info / Model / Note / Attachments pill tabs — shared by the
  /// portrait and landscape bodies so the two can never drift apart.
  Widget _buildTabsRow(BuildContext context, bool isDarkTheme) {
    return ShadowScrollRow(
      child: Row(
        children: [
          buildWidgetVehicleDetailsLog(
            context: context,
            headText: "Tax Info",
            index: 0,
            isDarkTheme: isDarkTheme,
          ),
          buildWidgetVehicleDetailsLog(
            key: const Key("test_case_switch_vehicleDetails_model_key"),
            context: context,
            headText: "Model",
            index: 1,
            isDarkTheme: isDarkTheme,
          ),
          buildWidgetVehicleDetailsLog(
            key: const Key("test_case_switch_vehicleDetails__notes_key"),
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
    );
  }

  /// Landscape: a wide screen has room to show the vehicle details and the
  /// tab area side by side instead of one tall scroll that hides one below
  /// the other — details on the left, pill tabs + their content on the right.
  Widget _buildLandscapeBody({
    required BuildContext context,
    required VehiclesDetailsProvider provider,
    required bool isDarkTheme,
    required Widget detail1,
    required Widget detail2,
  }) {
    final dividerColor = isDarkTheme
        ? AllDesigns.greyShade800Color
        : AllDesigns.greyShade300Color;
    final height = MediaQuery.sizeOf(context).height;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 4,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
            child: Column(
              children: [detail1, const SizedBox(height: 10), detail2],
            ),
          ),
        ),
        SizedBox(
          height: height * 0.65,
          child: VerticalDivider(width: 1, thickness: 1, color: dividerColor),
        ),
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTabsRow(context, isDarkTheme),
                const SizedBox(height: 0),
                buildBottomDetailsContainer(
                  context: context,
                  provider: provider,
                  isDarkTheme: isDarkTheme,
                  height: height * 0.65,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Every tab (Tax Info, Model, Note, Attachments) draws its own header row,
  /// hairline and body inset, so the card around them must not pad again.
  bool _tabOwnsPadding(int index) => true;

  Widget buildBottomDetailsContainer({
    required BuildContext context,
    required VehiclesDetailsProvider provider,
    required bool isDarkTheme,
    double? height,
  }) {
    final size = MediaQuery.of(context).size;
    return SizedBox(
      width: double.infinity,
      height: height ?? size.height * 0.5,
      child: MoboCard(
        margin: EdgeInsets.zero,

        /// The Note and Attachments tabs lay out their own header/divider/
        /// body padding edge to edge, so the card adds none for them.
        padding: _tabOwnsPadding(provider.selectedVehicleDetailsIndex)
            ? EdgeInsets.zero
            : const EdgeInsets.fromLTRB(20, 10, 20, 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: _tabOwnsPadding(provider.selectedVehicleDetailsIndex)
                    ? EdgeInsets.zero
                    : const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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

      /// Same pill as the Event app's tab row: transparent with a hairline
      /// border, 40 tall, solid black (white in dark) when selected.
      child: AnimatedContainer(
        key: key,
        duration: const Duration(milliseconds: 100),
        height: 40,
        alignment: Alignment.center,
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDarkTheme ? Colors.white : Colors.black)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDarkTheme ? Colors.grey[700]! : Colors.black12,
          ),
        ),
        child: buildText(
          headText ?? "",
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          color: isSelected
              ? (isDarkTheme ? Colors.black : Colors.white)
              : (isDarkTheme ? Colors.white : Colors.black),
          fontWeight: FontWeight.w700,
          fontSize: 14,
          letterSpacing: 0,
        ),
      ),
    );
  }

  Widget _buildSelectedContent(
    int index,
    bool isDarkTheme,
    VehiclesDetailsProvider provider,
  ) {
    /// Read-only: tax, model, notes and attachments are all edited from the
    /// Edit screen (the pencil in the app bar), never inline here.
    return VehicleInfoTabContent(
      index: index,
      editable: false,
      isDarkTheme: isDarkTheme,
      vehicleId: widget.vehicleId,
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
