import 'package:mobo_projects/features/settings/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/drivers/drivers_page_provider.dart';
import 'package:mobo_projects/features/vehicles/vehicles_provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:lottie/lottie.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_view.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/responsive_utils.dart';
import '../../core/utils/safe_image_bytes.dart';
import '../../shared/widgets/avatars/initials_avatar.dart';
import '../../shared/widgets/empty_state.dart';
import 'package:mobo_projects/models/model_fleet_dashboard_data.dart';
import 'package:mobo_projects/features/bottom_navigation_bar/bottom_navigation_bar_provider.dart';
import 'dashboard_provider.dart';

/// Overview of the fleet: counts, costs and what is due soon.
class DashboardPage extends StatefulWidget {
  /// Shows the page without asking Odoo for the user's rights, for tests.
  final bool isTest;
  const DashboardPage({super.key, this.isTest = false});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Future<void> _onRefresh() async {
    await context.read<DashboardProvider>().refreshDashboard(context);
  }

  @override
  void initState() {
    super.initState();
    if (widget.isTest) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final fleetPerm = context.read<FleetPermissionProvider>();
      final dashboardProvider = context.read<DashboardProvider>();
      await fleetPerm.ensurePermissionChecked();
      if (!mounted || !fleetPerm.canAccessFleet) return;
      await dashboardProvider.fetchDashboardNewData();
      await dashboardProvider.loadUser();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isTest) {
      return _buildDashboardContent(context);
    }
    return FleetPermissionView(
      pageName: "Dashboard",
      child: _buildDashboardContent(context),
    );
  }

  Widget _buildDashboardContent(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RefreshIndicator(
        onRefresh: _onRefresh,
        color: AppTheme.primaryColor,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: ResponsiveUtils.constrainedContent(
            context,
            Consumer<DashboardProvider>(
              builder: (context, provider, _) {
                final data = provider.modelFleetDashboardData;
                final error = provider.loadError;
                if (!provider.isDashboardDataLoading && data == null) {
                  if (error != null) return _buildLoadError(error);

                  /// Nothing loaded yet for this account. After a failure only
                  /// the user tries again, so this can't go on forever.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    provider.fetchDashboardNewData();
                    if (provider.userName.isEmpty) provider.loadUser();
                  });
                }
                if (provider.isDashboardDataLoading || data == null) {
                  return dashboardShimmerWidget(context, isDarkTheme);
                }

                if (data.quickStats == null) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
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
                        buildText(
                          text: "No Records Available",
                          fontSize: 18,
                          fontWeight: FontWeight.normal,
                        ),
                      ],
                    ),
                  );
                }

                final quickStats = data.quickStats;
                final costOverview = data.costOverview;
                final upcoming = data.upcoming;
                final showToday = provider.showTodayCost;
                final periodCost =
                    (showToday ? costOverview?.today : costOverview?.month) ??
                    PeriodCost.zero;
                final periodLabel = showToday
                    ? "Today's spend"
                    : "This month's spend";

                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      if (error != null) _buildStaleNotice(error, isDarkTheme),
                      buildWelcomeCard(
                        context: context,
                        wishText:
                            "Good ${provider.greetings}, ${provider.userName.split(RegExp(r'\s+')).first}!",
                        wishTextFontSize: 19,
                        subText: "Manage Your Fleet Operation Efficiently",
                        subTextColor: AppTheme.secondaryColor,
                        subTextFontSize: 13,
                        provider: provider,
                        isDarkTheme: isDarkTheme,
                      ),
                      const SizedBox(height: 18),
                      buildText(
                        text: "Quick Stats",
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: isDarkTheme ? Colors.white : Colors.black87,
                      ),
                      const SizedBox(height: 15),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,

                        /// The first card starts flush with the 15px page
                        /// gutter (same line as the headings and tiles); let
                        /// its shadow draw outside the scroll area instead of
                        /// insetting the card to make room for it.
                        clipBehavior: Clip.none,
                        child: Row(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 8),
                              child: buildWidgetQuickStats(
                                isDarkTheme: isDarkTheme,
                                context: context,
                                count: quickStats?.totalVehicles.toInt() ?? 0,
                                headText: "Total vehicles",
                                subtext: "Count of Total vehicles",
                                color: StatusColors.green,
                                onTap: () => _openVehicles(context, null),
                              ),
                            ),
                            const SizedBox(width: 12),

                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 8),
                              child: buildWidgetQuickStats(
                                isDarkTheme: isDarkTheme,

                                context: context,
                                count: quickStats?.activeDrivers.toInt() ?? 0,
                                headText: "Active Drivers",
                                subtext: "Count of Active Drivers",
                                color: StatusColors.blue,
                                onTap: () => _openDrivers(
                                  context,
                                  DriversPageProvider.assignedFilter,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),

                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 8),
                              child: buildWidgetQuickStats(
                                isDarkTheme: isDarkTheme,
                                context: context,
                                count:
                                    quickStats?.vehiclesInService.toInt() ?? 0,
                                headText: "Vehicle Service",
                                subtext: "Vehicles in service",
                                color: StatusColors.orange,
                                onTap: () => context
                                    .read<BottomNavigationBarProvider>()
                                    .openTab(
                                      FleetTabs.activity,
                                      activityTabIndex: ActivityTabs.service,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 8),
                              child: buildWidgetQuickStats(
                                isDarkTheme: isDarkTheme,

                                context: context,
                                count: quickStats?.vehiclesInUse.toInt() ?? 0,
                                headText: "Vehicle (in use)",
                                subtext: "Vehicles currently in use",
                                color: Colors.deepPurple,
                                onTap: () => _openVehicles(context, 'In Use'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          buildText(
                            text: "Cost Overview",
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: isDarkTheme ? Colors.white : Colors.black87,
                          ),
                          _buildCostPeriodToggle(
                            isDark: isDarkTheme,
                            showToday: provider.showTodayCost,
                            onChanged: provider.setShowTodayCost,
                          ),
                        ],
                      ),

                      if (costOverview?.skipsCompanies ?? false) ...[
                        const SizedBox(height: 4),
                        buildText(
                          text:
                              "Costs of companies with another currency are "
                              "not included.",
                          maxLines: 2,
                          fontSize: 12,
                          fontWeight: FontWeight.normal,
                          color: AppTheme.secondaryLabelColor(isDarkTheme),
                        ),
                      ],

                      const SizedBox(height: 10),

                      /// The two half-width tiles sit in one row stretched to
                      /// the taller one, so they always share a height.
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: buildWidgetCostOverview(
                                isDarkTheme: isDarkTheme,

                                context: context,
                                costOverviewCount: periodCost.fleet.toDouble(),
                                costOverviewMainText: "Fleet Cost",
                                costOverviewSubText:
                                    "$periodLabel · Service + Contracts",
                                color: StatusColors.green,
                                icon: HugeIcons.strokeRoundedWallet01,
                                onTap: () => context
                                    .read<BottomNavigationBarProvider>()
                                    .openTab(FleetTabs.activity),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: buildWidgetCostOverview(
                                isDarkTheme: isDarkTheme,

                                context: context,
                                costOverviewCount: periodCost.fuel.toDouble(),
                                costOverviewMainText: "Fuel Cost",
                                costOverviewSubText: "Fuel expenses",
                                color: StatusColors.blue,
                                icon: HugeIcons.strokeRoundedFuelStation,
                                onTap: () => context
                                    .read<BottomNavigationBarProvider>()
                                    .openTab(
                                      FleetTabs.activity,
                                      activityTabIndex: ActivityTabs.fuel,
                                      activityFilter: showToday
                                          ? ActivityPageProvider.todayFilter
                                          : ActivityPageProvider
                                                .thisMonthFilter,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      buildWidgetCostOverview(
                        isDarkTheme: isDarkTheme,
                        context: context,

                        /// Follows the Today/Month toggle like Fleet Cost and Fuel
                        /// Cost, and opens the Service tab on that same window so
                        /// the list is exactly what the figure adds up.
                        costOverviewCount: periodCost.service.toDouble(),
                        costOverviewMainText: "Service & Repair",
                        costOverviewSubText: "$periodLabel · Maintenance",
                        color: StatusColors.orange,
                        icon: HugeIcons.strokeRoundedTools,
                        onTap: () =>
                            context.read<BottomNavigationBarProvider>().openTab(
                              FleetTabs.activity,
                              activityTabIndex: ActivityTabs.service,
                              activityFilter: showToday
                                  ? ActivityPageProvider.todayFilter
                                  : ActivityPageProvider.thisMonthFilter,
                            ),
                      ),
                      const SizedBox(height: 20),

                      buildText(
                        text: "Cost Analysis",
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: isDarkTheme ? Colors.white : Colors.black87,
                      ),
                      const SizedBox(height: 10),
                      buildCostTrendChart(
                        isDarkTheme: isDarkTheme,
                        data: data.monthlyCostTrend,
                      ),
                      const SizedBox(height: 10),
                      buildCostBreakdownCard(
                        isDarkTheme: isDarkTheme,
                        fuelCost: costOverview?.fuelCost.toDouble() ?? 0.0,

                        /// Already net of fuel — the provider excludes fuel
                        /// types from this total, so subtracting it again
                        /// understated the slice (and could go negative).
                        serviceCost:
                            costOverview?.serviceAndRepairCost.toDouble() ??
                            0.0,
                        contractCost:
                            costOverview?.contractCost.toDouble() ?? 0.0,
                      ),
                      const SizedBox(height: 20),
                      buildText(
                        text: "Upcoming",
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: isDarkTheme ? Colors.white : Colors.black87,
                      ),
                      const SizedBox(height: 10),

                      /// Two half-width tiles per row, stretched to the taller one.
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: buildWidgetUpcoming(
                                isDarkTheme: isDarkTheme,
                                context: context,
                                upcomingCount:
                                    upcoming?.contractRenewal.toDouble() ??
                                    0.00,
                                upcomingMainText: "Contract renewals",
                                upcomingSubText: "Contracts to renew",
                                color: StatusColors.green,
                                icon: HugeIcons.strokeRoundedProfile,
                                onTap: () => context
                                    .read<BottomNavigationBarProvider>()
                                    .openTab(
                                      FleetTabs.activity,
                                      activityTabIndex: ActivityTabs.contract,
                                      activityFilter: 'Expired',
                                    ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: buildWidgetUpcoming(
                                isDarkTheme: isDarkTheme,
                                context: context,
                                upcomingCount:
                                    upcoming?.serviceDues.toDouble() ?? 0.00,
                                upcomingMainText: "Services overdue",
                                upcomingSubText: "Past their date",
                                color: StatusColors.blue,
                                icon: HugeIcons.strokeRoundedProfile,
                                onTap: () => context
                                    .read<BottomNavigationBarProvider>()
                                    .openTab(
                                      FleetTabs.activity,
                                      activityTabIndex: ActivityTabs.service,
                                      activityFilter:
                                          ActivityPageProvider.overdueFilter,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      buildWidgetUpcoming(
                        isDarkTheme: isDarkTheme,
                        context: context,
                        upcomingCount:
                            upcoming?.insuranceExpiry.toDouble() ?? 0.00,
                        upcomingMainText: "Insurance expiry",
                        upcomingSubText: "Insurance expiration",
                        color: StatusColors.orange,
                        icon: HugeIcons.strokeRoundedProfile,
                        onTap: () =>
                            context.read<BottomNavigationBarProvider>().openTab(
                              FleetTabs.activity,
                              activityTabIndex: ActivityTabs.contract,
                              activityFilter: 'Insurance Expired',
                            ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// The figures couldn't be loaded: why, and a way to try again.
  Widget _buildLoadError(String error) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        EmptyState(
          title: "Couldn't load the dashboard",
          subtitle: error,
          icon: Icons.cloud_off_outlined,
          actionLabel: 'Retry',
          onAction: _onRefresh,
        ),
      ],
    );
  }

  /// Line above figures that couldn't be refreshed, so that they aren't taken
  /// for current ones.
  Widget _buildStaleNotice(String error, bool isDarkTheme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 18,
            color: StatusColors.red,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$error These are the figures loaded before.',
              style: TextStyle(
                fontSize: 12,
                color: isDarkTheme ? Colors.white70 : Colors.black87,
              ),
            ),
          ),
          TextButton(onPressed: _onRefresh, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// A single-style text, cut off with an ellipsis when it doesn't fit.
Widget buildText({
  required String? text,
  required double? fontSize,
  required FontWeight fontWeight,
  Color? color,
  double letterSpacing = 0,
  double? height,
  int? maxLines,
}) {
  /// The style intentionally sets no `fontFamily`: it merges onto the ambient
  /// theme style, which is Manrope app-wide.
  return Text(
    text ?? "",
    maxLines: maxLines,
    style: TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: height,
      color: color,
    ),
    overflow: TextOverflow.ellipsis,
  );
}

/// The greeting at the top of the dashboard, with the user's picture.
Widget buildWelcomeCard({
  required String? wishText,
  required double? wishTextFontSize,
  required String? subText,
  required Color subTextColor,
  required BuildContext context,
  required double? subTextFontSize,
  required DashboardProvider provider,
  required bool isDarkTheme,
}) {
  /// Odoo's `image_1920` returns `false` (not simply absent) when unset, and
  /// a stale/truncated sync can leave a few garbage bytes behind either way
  /// — both read as "non-null"/"non-empty" to a bare check, but neither
  /// decodes as an image, which throws an uncaught "Invalid image data"
  /// exception on every frame even though the `errorBuilder` below already
  /// recovers visually.
  final safeAvatarBytes = safeImageBytes(provider.uint8list);
  final hasAvatar = safeAvatarBytes != null;

  /// The user's name/greeting/avatar load in a second, separate step after
  /// the dashboard's own stats/charts (see [DashboardProvider.loadUser]), so this card can still be asked to render before that
  /// step finishes — showing "Good !" next to a bare "?" placeholder rather
  /// than the shimmer the rest of the dashboard shows while loading.
  final isUserDataLoading = provider.userName.isEmpty;

  return Container(
    key: const Key('welcome_card'),
    width: double.infinity,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(10),
      color: AllDesigns.appColor,
    ),
    child: Padding(
      padding: const EdgeInsets.only(left: 15, right: 15, top: 28, bottom: 28),
      child: isUserDataLoading
          ? _buildWelcomeCardShimmer()
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        wishText ?? '',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                      ),
                      Text(
                        subText ?? '',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.visible,
                      ),
                    ],
                  ),
                ),
                hasAvatar
                    ? ClipOval(
                        key: const Key('welcome_avatar'),
                        child: Image.memory(
                          safeAvatarBytes,

                          /// Matches the no-photo `InitialsAvatar` fallback
                          /// below (and the shimmer placeholder) exactly —
                          /// they used to be 50px against this branch's 68px,
                          /// so the whole card visibly shrank the moment a
                          /// user with a real profile photo finished loading.
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return InitialsAvatar(
                              name: provider.userName,
                              diameter: 68,
                            );
                          },
                        ),
                      )
                    : InitialsAvatar(
                        key: const Key('welcome_avatar'),
                        name: provider.userName,
                        diameter: 68,
                      ),
              ],
            ),
    ),
  );
}

/// Shimmer placeholder for [buildWelcomeCard] while the user's name/avatar
/// are still loading — white opacity pairs on the card's own primary-color
/// background per the dashboard greeting card's loading spec, matching the
/// two-line text block and the avatar circle it stands in for.
Widget _buildWelcomeCardShimmer() {
  return Shimmer.fromColors(
    key: const Key('welcome_card_shimmer'),
    baseColor: Colors.white.withValues(alpha: 0.25),
    highlightColor: Colors.white.withValues(alpha: 0.5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 18,
                width: 190,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 13,
                width: 220,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 68,
          height: 68,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
          ),
        ),
      ],
    ),
  );
}

/// Wraps a dashboard tile so its figure drills into the records behind it.
///
/// One place for the hit area, so every tile gets the same 12px-rounded
/// InkWell; a tile with nothing sensible to open passes no [onTap] and
/// renders exactly as it did before.
Widget _tappableTile({required Widget child, VoidCallback? onTap}) {
  if (onTap == null) return child;
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(AppRadius.md),
    child: child,
  );
}

/// A tile of the "Quick Stats" row.
///
/// [onTap] is what the tile's number drills into — the list the figure was
/// counted from. Tiles without a meaningful destination simply pass none and
/// stay inert rather than navigating somewhere arbitrary.
Widget buildWidgetQuickStats({
  required BuildContext context,
  required String? headText,
  required int count,
  required String? subtext,
  required Color? color,
  required bool isDarkTheme,
  VoidCallback? onTap,
}) {
  /// Mirrors the Sales app's Sales Performance metric card.
  return _tappableTile(
    onTap: onTap,
    child: Container(
      key: const Key('test_case_quick_stats_container_key'),
      width: 240,
      constraints: const BoxConstraints(minHeight: 120),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDarkTheme ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: isDarkTheme
                ? Colors.black.withValues(alpha: 0.3)
                : Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            spreadRadius: 2,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            headText.toString(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDarkTheme ? Colors.grey[300] : Colors.grey[600],
              letterSpacing: 0.2,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Text(
            count.toString(),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: isDarkTheme ? Colors.white : Colors.grey[900],
              letterSpacing: -0.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            subtext.toString(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isDarkTheme ? Colors.grey[400] : Colors.grey[500],
              height: 1.3,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Container(
            height: 3,
            width: 40,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Today / Month pill for the Cost Overview header (segmented control).
Widget _buildCostPeriodToggle({
  required bool isDark,
  required bool showToday,
  required ValueChanged<bool> onChanged,
}) {
  Widget segment(String label, bool today) {
    final selected = showToday == today;
    return GestureDetector(
      onTap: () => onChanged(today),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryColor : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected
                ? Colors.white
                : (isDark ? Colors.white70 : Colors.black54),
          ),
        ),
      ),
    );
  }

  return Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: isDark ? Colors.grey[800] : Colors.grey[100],
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [segment("Today", true), segment("Month", false)],
    ),
  );
}

/// 1010 -> "1.01K", 1500000 -> "1.5M", 2.5e9 -> "2.5B". Two decimals are kept
/// (trailing zeros dropped) so the figure stays accurate — 1,010 must not
/// collapse to "1K". Below 1000 the value is shown as is.
String formatCompactAmount(num value) {
  String trim(double v, int decimals) {
    final text = v.toStringAsFixed(decimals);
    return text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;
  }

  final abs = value.abs().toDouble();
  final sign = value < 0 ? '-' : '';
  const units = [(1e12, 'T'), (1e9, 'B'), (1e6, 'M'), (1e3, 'K')];
  for (var i = 0; i < units.length; i++) {
    final (size, suffix) = units[i];
    if (abs >= size) {
      var scaled = abs / size;

      /// 999.96K rounds to "1000K" — promote it to the next unit instead.
      if (double.parse(scaled.toStringAsFixed(2)) >= 1000 && i > 0) {
        return '$sign${trim(abs / units[i - 1].$1, 2)}${units[i - 1].$2}';
      }
      return '$sign${trim(scaled, 2)}$suffix';
    }
  }
  return '$sign${trim(abs, 2)}';
}

/// An amount with its currency symbol: "$1.19K", "€1.19K". A text-style symbol
/// ("AED", "Rs") gets a space so it doesn't run into the digits, and a
/// negative amount keeps its sign in front: "-$5". With [symbolAfter] the
/// symbol goes behind the amount, as Odoo writes some currencies: "1.19K €".
String formatCurrencyCompact(
  String symbol,
  num value, {
  bool symbolAfter = false,
}) {
  final text = formatCompactAmount(value);
  if (symbolAfter) return '$text $symbol';
  final negative = text.startsWith('-');
  final digits = negative ? text.substring(1) : text;
  final needsSpace =
      symbol.length > 1 && RegExp(r'[A-Za-z.]$').hasMatch(symbol);
  return '${negative ? '-' : ''}$symbol${needsSpace ? ' ' : ''}$digits';
}

/// A tile of the Cost Overview: a figure, what it is and an icon.
Widget buildWidgetCostOverview({
  required BuildContext context,
  required double? costOverviewCount,
  required String? costOverviewMainText,
  required String? costOverviewSubText,
  required Color? color,
  required List<List<dynamic>> icon,
  required bool isDarkTheme,
  VoidCallback? onTap,
  bool isAmount = true,
  Key containerKey = const Key('test_case_cost_overview_container_key'),
}) {
  final count = costOverviewCount ?? 0;
  final String figure;
  if (isAmount) {
    /// The active company's currency; no symbol until it is known, rather
    /// than a wrong one.
    final currency = context.watch<SettingsProvider?>()?.companyCurrency;
    figure = currency == null
        ? formatCompactAmount(count)
        : formatCurrencyCompact(
            currency.symbol,
            count,
            symbolAfter: currency.symbolAfter,
          );
  } else {
    figure = formatCompactAmount(count);
  }
  return _tappableTile(
    onTap: onTap,
    child: Container(
      key: containerKey,

      /// Tall tile like the Manufacturing Orders grid: roomy, with the icon
      /// chip centred on the right.
      constraints: const BoxConstraints(minHeight: 132),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDarkTheme
            ? AllDesigns.greyShade800Color
            : AllDesigns.whiteColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDarkTheme ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),

      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    alignment: Alignment.center,
                    fit: BoxFit.scaleDown,
                    child: buildText(
                      text: figure,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 5),
                  buildText(
                    text: costOverviewMainText,
                    maxLines: 2,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDarkTheme
                        ? AllDesigns.whiteColor
                        : AllDesigns.greyShade600Color,
                  ),
                  const SizedBox(height: 5),
                  buildText(
                    text: costOverviewSubText,
                    maxLines: 2,
                    fontSize: 11,
                    fontWeight: FontWeight.normal,
                    color: isDarkTheme
                        ? AllDesigns.whiteColor
                        : AllDesigns.greyShade500Color,
                  ),
                ],
              ),
            ),
            SizedBox(width: 10),
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: (color ?? StatusColors.grey).withValues(alpha: 0.1),
              ),
              child: HugeIcon(
                icon: icon,
                color: color ?? StatusColors.grey,
                size: 24,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Monthly cost trend — a single series (total fleet cost), so per the
/// house dataviz rules it carries no legend box; the section title above it
/// and the "Cost Trend" panel title already name what it is.
Widget buildCostTrendChart({
  required bool isDarkTheme,
  required List<MonthlyCostPoint> data,
}) {
  final double maxAmount = data.isEmpty
      ? 0.0
      : data.map((e) => e.amount).reduce((a, b) => a > b ? a : b);
  // fl_chart's maxY can't be 0 (it would collapse the axis), and headroom
  // above the tallest bar keeps its value label from touching the panel edge.
  final double chartMaxY = maxAmount <= 0 ? 1.0 : maxAmount * 1.25;

  return Container(
    key: const Key('test_case_cost_trend_container_key'),
    decoration: BoxDecoration(
      color: AppTheme.surface(isDarkTheme),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDarkTheme ? 0.18 : 0.07),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: "Cost Trend",
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade600Color,
        ),
        const SizedBox(height: 4),
        buildText(
          text: "Fuel, service and contract cost, last 6 months",
          fontSize: 12,
          fontWeight: FontWeight.normal,
          color: AppTheme.secondaryLabelColor(isDarkTheme),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 160,
          child: data.isEmpty
              ? Center(
                  child: buildText(
                    text: "No cost data yet",
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                    color: AppTheme.secondaryLabelColor(isDarkTheme),
                  ),
                )
              : BarChart(
                  BarChartData(
                    maxY: chartMaxY,
                    alignment: BarChartAlignment.spaceAround,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) =>
                            isDarkTheme ? Colors.black87 : Colors.white,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          return BarTooltipItem(
                            formatCompactAmount(rod.toY),
                            TextStyle(
                              color: AppTheme.valueColor(isDarkTheme),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          );
                        },
                      ),
                    ),
                    titlesData: FlTitlesData(
                      show: true,
                      leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 24,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();
                            if (index < 0 || index >= data.length) {
                              return const SizedBox();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                data[index].monthLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.secondaryLabelColor(
                                    isDarkTheme,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: data.asMap().entries.map((entry) {
                      return BarChartGroupData(
                        x: entry.key,
                        barRods: [
                          BarChartRodData(
                            toY: entry.value.amount,
                            color: AppTheme.primaryColor,
                            width: 18,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
        ),
      ],
    ),
  );
}

/// Cost breakdown by category — three categories on one panel, each its own
/// fixed hue and directly labeled, so identity never rests on color alone
/// and no separate legend box is needed.
Widget buildCostBreakdownCard({
  required bool isDarkTheme,
  required double fuelCost,
  required double serviceCost,
  required double contractCost,
}) {
  final double maxAmount = [
    fuelCost,
    serviceCost,
    contractCost,
  ].reduce((a, b) => a > b ? a : b);

  return Container(
    key: const Key('test_case_cost_breakdown_container_key'),
    decoration: BoxDecoration(
      color: AppTheme.surface(isDarkTheme),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDarkTheme ? 0.25 : 0.06),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildText(
          text: "Cost Breakdown",
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: isDarkTheme
              ? AllDesigns.whiteColor
              : AllDesigns.greyShade600Color,
        ),
        const SizedBox(height: 4),
        buildText(
          text: "All-time, by category",
          fontSize: 12,
          fontWeight: FontWeight.normal,
          color: AppTheme.secondaryLabelColor(isDarkTheme),
        ),
        const SizedBox(height: 16),
        _costBreakdownRow(
          label: "Fuel",
          amount: fuelCost,
          maxAmount: maxAmount,
          color: StatusColors.blue,
          isDarkTheme: isDarkTheme,
        ),
        _costBreakdownRow(
          label: "Service & Repair",
          amount: serviceCost,
          maxAmount: maxAmount,
          color: StatusColors.orange,
          isDarkTheme: isDarkTheme,
        ),
        _costBreakdownRow(
          label: "Contracts",
          amount: contractCost,
          maxAmount: maxAmount,
          color: StatusColors.teal,
          isDarkTheme: isDarkTheme,
          isLast: true,
        ),
      ],
    ),
  );
}

Widget _costBreakdownRow({
  required String label,
  required double amount,
  required double maxAmount,
  required Color color,
  required bool isDarkTheme,
  bool isLast = false,
}) {
  final double fraction = maxAmount <= 0
      ? 0.0
      : (amount / maxAmount).clamp(0.0, 1.0);

  return Padding(
    padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                buildText(
                  text: label,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade700Color,
                ),
              ],
            ),
            buildText(
              text: formatCompactAmount(amount),
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.blackColor,
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 8,
            backgroundColor: isDarkTheme
                ? Colors.grey[700]
                : AllDesigns.greyShade300Color,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    ),
  );
}

/// A tile of the "Upcoming" section — same tile as the cost overview, so the two sections
/// size, wrap and shrink identically; the count is a whole number.
Widget buildWidgetUpcoming({
  required BuildContext context,
  required double? upcomingCount,
  required String? upcomingMainText,
  required String? upcomingSubText,
  required Color? color,
  required List<List<dynamic>> icon,
  required bool isDarkTheme,
  VoidCallback? onTap,
}) {
  return buildWidgetCostOverview(
    context: context,
    costOverviewCount: upcomingCount,
    costOverviewMainText: upcomingMainText,
    costOverviewSubText: upcomingSubText,
    color: color,
    icon: icon,
    isDarkTheme: isDarkTheme,
    onTap: onTap,
    isAmount: false,
    containerKey: const Key('test_case_upcoming_container_key'),
  );
}

/// Placeholder in the shape of the dashboard while it loads.
Widget dashboardShimmerWidget(BuildContext context, bool isDarkTheme) {
  final size = MediaQuery.of(context).size;
  final baseColor = isDarkTheme ? Colors.grey.shade800 : Colors.grey.shade300;
  final highlightColor = isDarkTheme
      ? AllDesigns.greyShade800Color
      : AllDesigns.greyShade100Color;
  final boxColor = isDarkTheme ? Colors.grey.shade800 : Colors.white;
  return Shimmer.fromColors(
    key: const Key('test_case_dashboard_shimmer_check'),
    baseColor: baseColor,
    highlightColor: highlightColor,
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _box(height: size.height * 0.14, color: boxColor, radius: 10),

          const SizedBox(height: 20),

          _title(color: boxColor),
          const SizedBox(height: 10),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(
                4,
                (_) => Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: _box(
                    width: ResponsiveUtils.cappedFractionalWidth(context, 0.7),
                    height: 120,
                    color: boxColor,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),
          _title(color: boxColor),
          const SizedBox(height: 10),

          _box(height: 100, color: boxColor),
          const SizedBox(height: 10),
          _box(height: 100, color: boxColor),

          const SizedBox(height: 20),
          _title(color: boxColor),
          const SizedBox(height: 10),

          _box(height: 100, color: boxColor),
          const SizedBox(height: 10),
          _box(height: 100, color: boxColor),
        ],
      ),
    ),
  );
}

Widget _box({
  double height = 20,
  double width = double.infinity,
  required Color color,
  double radius = 16,
}) {
  return Container(
    height: height,
    width: width,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

Widget _title({required Color color}) {
  return Container(
    height: 20,
    width: 150,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(6),
    ),
  );
}

/// Opens the Vehicles tab showing exactly the records a dashboard figure
/// counted — [filter] null means the unfiltered list.
void _openVehicles(BuildContext context, String? filter) {
  context.read<VehiclesProvider>().showOnlyFilter(filter);
  context.read<BottomNavigationBarProvider>().openTab(FleetTabs.vehicles);
}

/// Same for the Drivers tab.
void _openDrivers(BuildContext context, String? filter) {
  context.read<DriversPageProvider>().showOnlyFilter(filter);
  context.read<BottomNavigationBarProvider>().openTab(FleetTabs.drivers);
}
