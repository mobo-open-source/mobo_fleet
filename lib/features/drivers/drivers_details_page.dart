import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:lottie/lottie.dart';
import 'package:mobo_projects/features/drivers/drivers_page_provider.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';
import 'package:mobo_projects/shared/widgets/empty_state.dart';
import 'package:mobo_projects/shared/widgets/inline_empty_note.dart';
import 'package:mobo_projects/core/utils/responsive_utils.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

/// A driver's contact details, vehicles and driving history.
class DriversDetailsPage extends StatefulWidget {
  final bool showFromDrivers;
  final int? vehicleId;
  const DriversDetailsPage({
    super.key,
    this.showFromDrivers = false,
    this.vehicleId,
  });

  @override
  State<DriversDetailsPage> createState() => _DriverDetailsState();
}

class _DriverDetailsState extends State<DriversDetailsPage> {
  String driverName = "-";
  int driverId = 0;
  String? driverPhotoBase64;

  /// False on the first frame: the provider then still holds what the last
  /// opened page loaded.
  bool _isStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _isStarted = true;
      _load(context.read<DriversPageProvider>());
    });
  }

  Future<void> _load(DriversPageProvider provider, {bool silent = false}) {
    final vehicleId = widget.vehicleId;
    if (widget.showFromDrivers && vehicleId != null) {
      return provider.fetchVehicleDrivingHistory(vehicleId: vehicleId);
    }
    return provider.fetchDriverDetails(driverId, silent: silent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;

    if (args != null) {
      driverName = args['name'] ?? "-";
      driverId = args['id'] ?? 0;
      driverPhotoBase64 = args['photo'];
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.read<DriversPageProvider>();

    final Uint8List? driverImageBytes = provider.decodeBase64Image(
      driverPhotoBase64,
    );
    final ImageProvider? driverImageProvider = provider.safeMemoryImage(
      driverImageBytes,
    );
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    return Consumer<DriversPageProvider>(
      builder: (context, provider, child) {
        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            surfaceTintColor: Colors.transparent,
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            elevation: 0,
            automaticallyImplyLeading: false,
            toolbarHeight: size.height * 0.08,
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
            title: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                buildText(
                  text: widget.showFromDrivers
                      ? "Driving History"
                      : "Driver's History",
                  fontSize: 22,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.blackColor,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ),
              ],
            ),
          ),
          body: Padding(
            padding: const EdgeInsets.all(15),
            child: RefreshIndicator(
              color: AllDesigns.appColor,
              backgroundColor: AllDesigns.whiteColor,
              onRefresh: () => _load(provider, silent: true),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: ResponsiveUtils.constrainedContent(
                  context,
                  Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      !_isStarted && widget.showFromDrivers
                          ? buildDrivingHistoryShimmer(isDarkTheme)
                          : widget.showFromDrivers
                          ? _buildVehicleDrivingHistory(
                              provider,
                              context,
                              isDarkTheme,
                              onRetry: () => _load(provider),
                            )
                          : !_isStarted || provider.isDriverDetailsLoading
                          ? buildDriverDetailsShimmer(isDarkTheme)
                          : provider.driverDetailsError != null
                          ? _loadError(
                              context,
                              title: "Couldn't load this driver",
                              reason: provider.driverDetailsError!,
                              onRetry: () => _load(provider),
                            )
                          : _driverDetailsWidget(
                              context: context,
                              provider: provider,
                              driverName: driverName,
                              isDarkTheme: isDarkTheme,
                              driverImageProvider: driverImageProvider,
                            ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Shown when a load failed, so that it can't be taken for "no data".
Widget _loadError(
  BuildContext context, {
  required String title,
  required String reason,
  required VoidCallback onRetry,
}) {
  return ConstrainedBox(
    constraints: BoxConstraints(
      minHeight: MediaQuery.of(context).size.height * 0.6,
    ),
    child: EmptyState(
      title: title,
      subtitle: reason,
      lottieAsset: 'assets/lotties/empty ghost.json',
      actionLabel: 'Retry',
      onAction: onRetry,
    ),
  );
}

Widget _driverDetailsWidget({
  required DriversPageProvider provider,
  required String driverName,
  required BuildContext context,
  required bool isDarkTheme,
  required ImageProvider? driverImageProvider,
}) {
  final vehicles = provider.modelFleetDashboardVehicleData?.records ?? const [];
  final history = provider.modelDrivingHistory?.records ?? const [];

  /// The titles of the history panels by vehicle id: the vehicles the driver
  /// has now, then the ones they had before.
  final historyTitles = <int, String>{
    for (final vehicle in vehicles)
      vehicle.id: "${vehicle.model} - (${vehicle.licensePlate})",
  };
  for (final record in history) {
    final vehicle = record.vehicleId;
    if (vehicle != null) {
      historyTitles.putIfAbsent(vehicle.id, () => vehicle.safeName);
    }
  }

  /// Section title: 18 / bold / dark.
  Widget sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: AppTheme.valueColor(isDarkTheme),
        ),
      ),
    ),
  );

  /// Secondary label (13 / w500 / grey) on the left, value
  /// (14 / w600 / dark) on the right.
  Widget infoRow(String label, String value, {Key? labelKey, Key? valueKey}) =>
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            key: labelKey,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppTheme.secondaryLabelColor(isDarkTheme),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              key: valueKey,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.valueColor(isDarkTheme),
              ),
            ),
          ),
        ],
      );

  Widget emptyNote(String text, List<List<dynamic>> icon, [String? subtitle]) =>
      InlineEmptyNote(icon: icon, title: text, subtitle: subtitle);

  return MoboPanel(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        /// Header: circular avatar (initial fallback) + name.
        Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: AppTheme.primaryTint,
              backgroundImage: driverImageProvider,
              child: driverImageProvider == null
                  ? Text(
                      driverName.isNotEmpty ? driverName[0].toUpperCase() : "?",
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                driverName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Divider(height: 1, color: AppTheme.cardBorder(isDarkTheme)),
        ),

        sectionTitle("Assigned Vehicles"),
        if (vehicles.isEmpty)
          emptyNote(
            "No vehicles registered",
            HugeIcons.strokeRoundedCar01,
            "Vehicles assigned to this driver will appear here",
          )
        else
          for (final vehicle in vehicles)
            MoboCard(
              borderOnly: true,
              margin: const EdgeInsets.only(bottom: 10),
              child: Column(
                children: [
                  infoRow("Model", vehicle.model),
                  const SizedBox(height: 10),
                  infoRow("License Plate", vehicle.licensePlate),
                ],
              ),
            ),

        const SizedBox(height: 6),
        if (historyTitles.isEmpty)
          sectionTitle("Driving History")
        else
          Consumer<DriversPageProvider>(
            builder: (context, p, _) {
              final ids = historyTitles.keys;
              final allExpanded = ids.every(
                (id) => p.vehicleDropdownStatus[id] ?? false,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        "Driving History",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.valueColor(isDarkTheme),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('driver_history_expand_collapse_all'),
                      onPressed: () =>
                          p.setAllVehicleDropdowns(ids, !allExpanded),
                      icon: HugeIcon(
                        icon: allExpanded
                            ? HugeIcons.strokeRoundedArrowUp01
                            : HugeIcons.strokeRoundedArrowDown01,
                        size: 18,
                      ),
                      label: Text(allExpanded ? "Collapse All" : "Expand All"),
                      style: TextButton.styleFrom(
                        foregroundColor: isDarkTheme
                            ? Colors.white
                            : Colors.black87,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        if (historyTitles.isEmpty)
          emptyNote(
            "No driving history",
            HugeIcons.strokeRoundedClock01,
            "Trips for this driver will appear here",
          )
        else
          for (final MapEntry(key: vehicleId, value: title)
              in historyTitles.entries)
            Consumer<DriversPageProvider>(
              builder: (context, provider, _) {
                final historyRecords = history
                    .where((record) => record.vehicleId?.id == vehicleId)
                    .toList();
                final showHistory =
                    provider.vehicleDropdownStatus[vehicleId] ?? false;

                return MoboCard(
                  key: const Key('test_case_container_finder'),
                  borderOnly: true,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        onTap: () => provider.toggleVehicleDropdown(vehicleId),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.valueColor(isDarkTheme),
                                  ),
                                ),
                              ),
                              buildIcon(
                                icon: showHistory
                                    ? HugeIcons.strokeRoundedArrowUp01
                                    : HugeIcons.strokeRoundedArrowDown01,
                                color: AppTheme.valueColor(isDarkTheme),
                                size: 22,
                                key: ValueKey(
                                  'driver_history_arrow_$vehicleId',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeInOut,
                        alignment: Alignment.topCenter,
                        child: !showHistory
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  0,
                                  14,
                                  14,
                                ),
                                child: historyRecords.isEmpty
                                    ? emptyNote(
                                        "No driving history",
                                        HugeIcons.strokeRoundedClock01,
                                      )
                                    : Column(
                                        children: [
                                          for (
                                            var i = 0;
                                            i < historyRecords.length;
                                            i++
                                          ) ...[
                                            if (i > 0)
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 10,
                                                    ),
                                                child: Divider(
                                                  height: 1,
                                                  color: AppTheme.cardBorder(
                                                    isDarkTheme,
                                                  ),
                                                ),
                                              ),
                                            infoRow(
                                              "Start Date",
                                              historyRecords[i].safeDateStart,
                                              labelKey: const Key(
                                                'test_case_driversHistory_start_date',
                                              ),
                                              valueKey: const Key(
                                                'test_case_driversHistory_start_date_value',
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            infoRow(
                                              "End Date",
                                              historyRecords[i].safeDateEnd,
                                              labelKey: const Key(
                                                'test_case_driversHistory_end_date',
                                              ),
                                              valueKey: const Key(
                                                'test_case_driversHistory_end_date_value',
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
      ],
    ),
  );
}

Widget _buildVehicleDrivingHistory(
  DriversPageProvider provider,
  BuildContext context,
  bool isDarkTheme, {
  required VoidCallback onRetry,
}) {
  if (provider.isDrivingHistoryLoading) {
    return buildDrivingHistoryShimmer(isDarkTheme);
  }

  final error = provider.drivingHistoryError;
  if (error != null) {
    return _loadError(
      context,
      title: "Couldn't load the driving history",
      reason: error,
      onRetry: onRetry,
    );
  }

  if (provider.drivingHistory.isEmpty) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              height: 200,
              width: 200,
              child: Lottie.asset('assets/lotties/empty ghost.json'),
            ),
            const SizedBox(height: 10),
            buildText(
              text: "No Driving History found",
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.blackColor,
              letterSpacing: 0,
            ),
          ],
        ),
      ),
    );
  }

  return ListView.separated(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: provider.drivingHistory.length,
    separatorBuilder: (_, __) => const SizedBox(height: 12),
    itemBuilder: (context, index) {
      final log = provider.drivingHistory[index];

      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDarkTheme ? AllDesigns.greyShade800Color : AllDesigns.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: AllDesigns.black12, blurRadius: 8)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            buildText(
              text: log.driverName.isEmpty ? "" : log.driverName,
              fontSize: 16,
              color: AllDesigns.appColor,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
            ),

            const SizedBox(height: 6),

            buildText(
              text: log.vehicleName.isEmpty ? "" : log.vehicleName,
              fontSize: 14,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade600Color,
              fontWeight: FontWeight.w400,
              letterSpacing: 0,
            ),

            const SizedBox(height: 10),

            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                buildIcon(
                  icon: HugeIcons.strokeRoundedCalendar03,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade600Color,
                  size: 20,
                ),
                const SizedBox(width: 5),
                buildText(
                  text: log.dateStartFormatted.isEmpty
                      ? ''
                      : log.dateStartFormatted,
                  fontSize: 13,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade600Color,
                  fontWeight: FontWeight.w300,
                  letterSpacing: 0,
                ),
                const SizedBox(width: 5),

                buildIcon(
                  icon: HugeIcons.strokeRoundedCalendar03,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade600Color,
                  size: 20,
                ),
                const SizedBox(width: 5),

                buildText(
                  text:
                      "Valid until ${log.dateEndFormatted.isEmpty ? '' : log.dateEndFormatted}",
                  fontSize: 13,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade600Color,
                  fontWeight: FontWeight.w300,
                  letterSpacing: 0,
                ),
              ],
            ),
            const SizedBox(height: 6),
            buildText(
              text: "Attachments: ${log.attachmentNumber}",
              fontSize: 13,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade600Color,
              fontWeight: FontWeight.w300,
              letterSpacing: 0,
            ),
          ],
        ),
      );
    },
  );
}

Widget buildText({
  required String? text,
  required double? fontSize,
  required Color color,
  required FontWeight fontWeight,
  required double? letterSpacing,
  Key? key,
}) {
  return Text(
    text ?? "",
    key: key,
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
  required Color? color,
  required double? size,
  void Function()? onTap,
  Key? key,
}) {
  return InkWell(
    onTap: onTap,
    child: HugeIcon(icon: icon, color: color, size: size, key: key),
  );
}

Widget buildDrivingHistoryShimmer(bool isDarkTheme) {
  final baseColor = isDarkTheme
      ? AllDesigns.greyShade700Color
      : Colors.grey.shade300;
  final highlightColor = isDarkTheme
      ? AllDesigns.greyShade600Color
      : Colors.grey.shade100;
  final cardColor = isDarkTheme ? AllDesigns.greyShade800Color : Colors.white;

  /// Only the bone shapes (lines) are wrapped in shimmer below — the card
  /// itself keeps the real card's own static background, so loading and
  /// loaded states read as "a card containing grey placeholder lines"
  /// instead of one flat, undifferentiated block (which is what happens
  /// when the card background and the bone shapes share the same color).
  Widget line({required double height, double widthFactor = 1.0}) {
    return Align(
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: widthFactor,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }

  return ListView.separated(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: 5,
    separatorBuilder: (_, __) => const SizedBox(height: 12),
    itemBuilder: (context, index) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Shimmer.fromColors(
          baseColor: baseColor,
          highlightColor: highlightColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              line(height: 16, widthFactor: 0.45),
              const SizedBox(height: 8),
              line(height: 14, widthFactor: 0.6),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: line(height: 12, widthFactor: 0.6),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FractionallySizedBox(
                        widthFactor: 0.6,
                        child: Container(
                          height: 12,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              line(height: 12, widthFactor: 0.4),
            ],
          ),
        ),
      );
    },
  );
}

Widget buildDriverDetailsShimmer(bool isDarkTheme) {
  final cardColor = isDarkTheme ? AllDesigns.greyShade800Color : Colors.white;
  final baseColor = isDarkTheme ? Colors.grey.shade700 : Colors.grey.shade300;
  final highlightColor = isDarkTheme
      ? Colors.grey.shade600
      : Colors.grey.shade100;

  return Column(
    children: [
      Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Shimmer.fromColors(
          baseColor: baseColor,
          highlightColor: highlightColor,
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.all(Radius.circular(15)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  height: 18,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),

      const SizedBox(height: 15),
      ...List.generate(
        2,
        (_) => _vehicleCardShimmer(
          cardColor: cardColor,
          baseColor: baseColor,
          highlightColor: highlightColor,
        ),
      ),
      const SizedBox(height: 15),
      ...List.generate(
        2,
        (_) => _vehicleCardShimmer(
          cardColor: cardColor,
          baseColor: baseColor,
          highlightColor: highlightColor,
        ),
      ),
    ],
  );
}

Widget _vehicleCardShimmer({
  required Color cardColor,
  required Color baseColor,
  required Color highlightColor,
}) {
  return Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: cardColor,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Shimmer.fromColors(
      baseColor: baseColor,
      highlightColor: highlightColor,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                height: 14,
                width: 120,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Container(
                height: 20,
                width: 20,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.all(Radius.circular(20)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 12,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    ),
  );
}
