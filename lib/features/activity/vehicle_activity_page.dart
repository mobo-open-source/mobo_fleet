import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/features/activity/activity_page.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/bottom_navigation_bar/bottom_navigation_bar_provider.dart';
import 'package:provider/provider.dart';

/// One Activity log tab (fuel / odometer / service / contract) scoped to a
/// single vehicle, opened from that vehicle's detail page.
///
/// It is its own route with a back arrow, pushed *on top of* the detail page —
/// so Back returns to the vehicle, rather than the old approach of switching
/// the home shell to its Activity tab and popping the detail page, which left
/// the shell as the root route and made Back close the app.
class VehicleActivityPage extends StatefulWidget {
  final int vehicleId;
  final int activityTabIndex;

  /// Shown under the title, e.g. the vehicle's licence plate.
  final String? vehicleLabel;

  const VehicleActivityPage({
    super.key,
    required this.vehicleId,
    required this.activityTabIndex,
    this.vehicleLabel,
  });

  /// Opens the page on top of the current route.
  static Future<void> open(
    BuildContext context, {
    required int vehicleId,
    required int activityTabIndex,
    String? vehicleLabel,
  }) {
    return Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => VehicleActivityPage(
          vehicleId: vehicleId,
          activityTabIndex: activityTabIndex,
          vehicleLabel: vehicleLabel,
        ),
      ),
    );
  }

  @override
  State<VehicleActivityPage> createState() => _VehicleActivityPageState();
}

class _VehicleActivityPageState extends State<VehicleActivityPage> {
  /// Held so [dispose] can use them — `context.read` isn't allowed there.
  late final ActivityPageProvider _activity;
  late final BottomNavigationBarProvider _nav;

  @override
  void initState() {
    super.initState();
    _activity = context.read<ActivityPageProvider>();
    _nav = context.read<BottomNavigationBarProvider>();
  }

  @override
  void dispose() {
    /// The Activity provider is an app-wide singleton, so the vehicle scope
    /// set for this page would otherwise leak into the shell's own Activity
    /// tab. Dropped after the frame (the tree is locked while disposing); only
    /// refetched when that tab is the one on screen underneath.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _activity.setVehicleId(null);
      if (_nav.index == FleetTabs.activity) _activity.onRefresh();
    });
    super.dispose();
  }

  String get _title {
    switch (widget.activityTabIndex) {
      case ActivityTabs.fuel:
        return 'Fuel Logs';
      case ActivityTabs.odometer:
        return 'Odometer Logs';
      case ActivityTabs.service:
        return 'Service Logs';
      case ActivityTabs.contract:
        return 'Contract Logs';
      default:
        return 'Activity';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AllDesigns.whiteColor : AllDesigns.blackColor;
    final label = widget.vehicleLabel?.trim() ?? '';

    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        leadingWidth: 50,
        leading: IconButton(
          tooltip: 'Back',
          icon: HugeIcon(
            icon: HugeIcons.strokeRoundedArrowLeft01,
            color: textColor,
            size: 25,
          ),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _title,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
            if (label.isNotEmpty)
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: isDark
                      ? AllDesigns.greyShade400Color
                      : AllDesigns.greyShade600Color,
                ),
              ),
          ],
        ),
      ),
      body: ActivityPage(
        vehicleId: widget.vehicleId,
        activityTabIndex: widget.activityTabIndex,
      ),
    );
  }
}
