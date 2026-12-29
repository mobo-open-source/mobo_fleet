import 'package:mobo_projects/shared/widgets/badges/group_by_pill.dart';
import 'package:flutter/material.dart';
import 'package:mobo_projects/models/contract_cost_frequency.dart';
import 'package:mobo_projects/models/model_activity_contract_log.dart'
    show VehicleContractItem;
import 'package:mobo_projects/models/model_activity_fuel_log.dart'
    show ServiceLog;
import 'package:mobo_projects/models/model_activity_odometer_log.dart'
    show OdometerLogItem;
import 'package:mobo_projects/models/model_activity_service_log.dart'
    show ServiceFuelLogItem;
import 'package:mobo_projects/core/theme/app_theme.dart' show StatusColors;
import 'package:mobo_projects/shared/widgets/empty_state.dart';
import 'package:mobo_projects/shared/widgets/sheets/adaptive_sheet.dart';
import 'package:mobo_projects/core/utils/app_date.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_fab.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/features/activity/activity_page_filter_bottom_sheet.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/add_odometer/add_odometer_log_page.dart';
import 'package:mobo_projects/features/add_service_fuel/add_service_fuel_log_page.dart';
import 'package:mobo_projects/features/add_contracts/add_contracts_log_page.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_view.dart';
import 'package:mobo_projects/features/settings/providers/settings_provider.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import 'package:mobo_projects/core/utils/responsive_utils.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_field.dart';
import 'package:mobo_projects/shared/widgets/pagination/pagination_controls.dart';
import 'package:mobo_projects/shared/widgets/badges/active_filters_badge.dart';
import 'package:mobo_projects/shared/widgets/list_empty_state.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';
import 'package:mobo_projects/shared/widgets/cards/shadow_bleed.dart';
import 'package:mobo_projects/shared/widgets/group_by/group_expansion_header.dart';
import 'package:mobo_projects/shared/widgets/group_by/app_group_expansion_tile.dart';

/// Lists the fuel, odometer, service and contract logs, one tab each.
class ActivityPage extends StatefulWidget {
  /// Shows the page without asking Odoo for the user's rights, for tests.
  final bool skipPermissionGate;

  /// When set, only this vehicle's logs are listed.
  final int? vehicleId;

  /// The tab to open, one of [ActivityTabs].
  final int? activityTabIndex;

  /// A filter to land the tab on (e.g. "Expired"), from a dashboard figure.
  final String? presetFilter;
  const ActivityPage({
    super.key,
    this.vehicleId,
    this.activityTabIndex,
    this.presetFilter,
    this.skipPermissionGate = false,
  });

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  /// Expand/collapse state for grouped-list tiles, keyed by group label.
  /// Shared across all four tabs since only one tab's grouped list is ever
  /// visible at a time, matching the single-map pattern already used by the
  /// Vehicles/Drivers list screens.
  final Map<String, bool> _expandedGroups = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<ActivityPageProvider>();
      if (!widget.skipPermissionGate) {
        final perm = context.read<FleetPermissionProvider>();
        await perm.ensurePermissionChecked();
        if (!mounted || !perm.canAccessFleet) return;
      }

      provider.setVehicleId(widget.vehicleId);
      if (widget.activityTabIndex != null) {
        provider.applyDashboardPreset(
          widget.activityTabIndex!,
          widget.presetFilter,
        );
      }
      switch (widget.activityTabIndex) {
        case ActivityTabs.odometer:
          provider.setSelectedActivityLog(1);
          break;

        case ActivityTabs.service:
          provider.setSelectedActivityLog(2);
          break;

        case ActivityTabs.contract:
          provider.setSelectedActivityLog(3);
          break;

        default:
          provider.setSelectedActivityLog(0);
      }
      provider.onRefresh();
    });
    // Review prompt is offered from the home shell (BottomNavigationBarPage).
  }

  @override
  Widget build(BuildContext context) {
    if (widget.skipPermissionGate) return _buildPageContent(context);

    return FleetPermissionView(
      pageName: "Activity",
      child: _buildPageContent(context),
    );
  }

  Widget _buildPageContent(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return Consumer<ActivityPageProvider>(
      builder: (context, provider, index) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          body: ResponsiveUtils.constrainedContent(
            context,
            Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              ///  Switching Activity (logs)
                              buildWidgetActivityLog(
                                context: context,
                                headText: "Fuel logs",
                                index: 0,
                                isDarkTheme: isDarkTheme,
                              ),
                              buildWidgetActivityLog(
                                context: context,
                                headText: "Odometer logs",
                                index: 1,
                                isDarkTheme: isDarkTheme,
                              ),
                              buildWidgetActivityLog(
                                context: context,
                                headText: "Service logs",
                                index: 2,
                                isDarkTheme: isDarkTheme,
                              ),
                              buildWidgetActivityLog(
                                context: context,
                                headText: "Contracts logs",
                                index: 3,
                                isDarkTheme: isDarkTheme,
                              ),
                              const SizedBox(width: 5),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  /// Matches the 16px gutter the vehicles and drivers lists use,
                  /// so the search bar is inset identically on all three.
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: MoboSearchField(
                    clearButtonKey: const Key('activity_clear_search'),
                    filterButtonKey: const Key('activity_filter_select'),
                    controller: provider.searchActivityText,
                    hintText: provider.searchHintText,
                    onChanged: provider.updateSearch,
                    onClear: provider.clearSearch,

                    /// Every tab has a Group By tab in the sheet; only
                    /// service/contract also have filter chips (the sheet
                    /// itself shows a placeholder on the Filter tab for the
                    /// other two — see `ActivityPageFilterBottomSheet`).
                    onFilterTap: () {
                      showAdaptiveSheet<void>(
                        context: context,
                        builder: (isDialog) => ActivityPageFilterBottomSheet(
                          isDarkTheme: isDarkTheme,
                          activityIndex: provider.selectedActivityIndex,
                          isDialog: isDialog,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),

                /// Refresh indicator for selected Index
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () => provider.pullRefresh(),
                    displacement: 60,
                    edgeOffset: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),

                      /// The lists carry their own 16px side padding inside the
                      /// bleed, so the card shadows have room to fade out
                      /// instead of being sliced flat at the list's edges (as
                      /// on the vehicles and drivers lists).
                      child: ShadowBleed(
                        child: _buildSelectedContent(
                          provider.selectedActivityIndex,
                          isDarkTheme,
                          provider,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          /// Floating Action Button
          floatingActionButton: Consumer<FleetPermissionProvider>(
            builder: (context, perm, _) {
              if (!perm.isFleetAdmin) {
                return const SizedBox.shrink();
              }

              /// Hidden while the currently selected tab's shimmer skeleton
              /// is showing (same "no data yet, still loading" condition
              /// each tab uses for its own shimmer) so it doesn't float
              /// over it — reappears once that tab's list or empty state
              /// is on screen.
              final bool isShimmering =
                  switch (provider.selectedActivityIndex) {
                    0 => provider.showFuelShimmer,
                    1 => provider.showOdometerShimmer,
                    2 => provider.showServiceShimmer,
                    3 => provider.showContractShimmer,
                    _ => false,
                  };
              if (isShimmering) {
                return const SizedBox.shrink();
              }
              return _buildSpeedDial(context, isDarkTheme);
            },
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
  }) {
    return Text(
      text ?? "",
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
      ),
    );
  }

  /// One pill of the tab row.
  Widget buildWidgetActivityLog({
    required BuildContext context,
    required String? headText,
    required int index,
    required bool isDarkTheme,
  }) {
    final provider = Provider.of<ActivityPageProvider>(context);
    final bool isSelected = provider.selectedActivityIndex == index;

    return InkWell(
      key: Key('activity_tab_$index'),
      onTap: () {
        provider.setSelectedActivityLog(index);
      },
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),

        /// Same pill as the Event app's tab row: transparent with a hairline
        /// border, 40 tall, solid black (white in dark) when selected.
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          height: 40,
          alignment: Alignment.center,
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
          child: Text(
            headText ?? "",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isSelected
                  ? (isDarkTheme ? Colors.black : Colors.white)
                  : (isDarkTheme ? Colors.white : Colors.black),
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }

  /// A tab whose logs couldn't be loaded: why, and a way to try again.
  Widget _errorTab(ActivityPageProvider provider, String title, String error) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        EmptyState(
          title: title,
          subtitle: error,
          icon: Icons.cloud_off_outlined,
          actionLabel: 'Retry',
          onAction: provider.onRefresh,
        ),
      ],
    );
  }

  /// Line above a list that couldn't be refreshed or paged, so the rows left
  /// on screen aren't taken for current ones.
  Widget _staleNotice(
    ActivityPageProvider provider,
    String error,
    bool isDarkTheme,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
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
              '$error These are the logs loaded before.',
              style: TextStyle(
                fontSize: 12,
                color: isDarkTheme ? Colors.white70 : Colors.black87,
              ),
            ),
          ),
          TextButton(onPressed: provider.onRefresh, child: const Text('Retry')),
        ],
      ),
    );
  }

  /// Empty result for an activity tab: the active-filter badge row (so the
  /// capsule doesn't vanish with the list), then the shared empty state.
  Widget _emptyTab({
    required String title,
    required int filterCount,
    String? groupByLabel,
    Future<void> Function()? onClear,
    Widget? extra,

    /// A search is active — Clear All then also resets the search text.
    bool isSearching = false,

    /// Off for tabs whose header already renders the badge row above the body.
    bool showFilterRow = true,
  }) {
    final bool hasFilters =
        filterCount > 0 || groupByLabel != null || isSearching;
    return Column(
      children: [
        if ((filterCount > 0 || groupByLabel != null) && showFilterRow) ...[
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ActiveFiltersBadge(
                      count: filterCount,
                      groupByPillVisible: groupByLabel != null,
                    ),
                    if (filterCount > 0 && groupByLabel != null)
                      const SizedBox(width: 8),
                    if (groupByLabel != null) _groupByPill(groupByLabel),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Expanded(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: MediaQuery.of(context).size.height * 0.6,
                child: ListEmptyState(
                  title: title,
                  hasFilters: hasFilters,
                  onClearAll: onClear == null ? null : () => onClear(),
                  extra: extra,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _groupByPill(String label) {
    return GroupByPill(label: label);
  }

  /// Generic grouped-list rendering shared by all four activity
  /// tabs: one collapsible [AppGroupExpansionTile] per group, each holding
  /// the same item cards the flat list uses. [groupTotal], when given, is the
  /// text of the tile's trailing badge (e.g. the group's total cost).
  ///
  /// Only the page on screen is grouped, so when there are more pages
  /// ([isPartial]) a line says that the groups and totals are not complete.
  Widget _buildGroupedList<T>({
    required bool isDarkTheme,
    required Map<String, List<T>> grouped,
    required dynamic icon,
    required String itemLabel,
    required Widget Function(T item) itemBuilder,
    required bool isPartial,
    String Function(List<T> items, SettingsProvider settings)? groupTotal,
  }) {
    final sortedKeys = grouped.keys.toList();
    final allExpanded = sortedKeys.every((key) => _expandedGroups[key] ?? true);
    final anyExpanded = sortedKeys.any((key) => _expandedGroups[key] ?? true);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        GroupExpansionHeader(
          groupCount: sortedKeys.length,
          allExpanded: allExpanded,
          anyExpanded: anyExpanded,
          isDark: isDarkTheme,
          onExpandAll: () {
            setState(() {
              for (final key in sortedKeys) {
                _expandedGroups[key] = true;
              }
            });
          },
          onCollapseAll: () {
            setState(() {
              for (final key in sortedKeys) {
                _expandedGroups[key] = false;
              }
            });
          },
        ),
        if (isPartial)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              groupTotal == null
                  ? 'Groups cover this page only.'
                  : 'Groups and totals cover this page only.',
              style: TextStyle(
                fontSize: 12,
                color: isDarkTheme ? Colors.white60 : Colors.black54,
              ),
            ),
          ),
        ...sortedKeys.map((key) {
          final itemsInGroup = grouped[key]!;
          final isExpanded = _expandedGroups[key] ?? true;
          return AppGroupExpansionTile(
            label: key,
            count: itemsInGroup.length,
            itemLabel: itemLabel,
            isDark: isDarkTheme,
            isExpanded: isExpanded,
            icon: icon,
            extraTrailing: groupTotal == null
                ? null
                : Consumer<SettingsProvider>(
                    builder: (context, settings, _) {
                      return ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.4,
                        ),
                        child: Text(
                          groupTotal(itemsInGroup, settings),
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AllDesigns.appColor,
                          ),
                        ),
                      );
                    },
                  ),
            onToggle: () {
              setState(() => _expandedGroups[key] = !isExpanded);
            },
            children: itemsInGroup
                .map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: itemBuilder(item),
                  ),
                )
                .toList(),
          );
        }),
      ],
    );
  }

  /// The sum of [items], one line per currency and [period] — a yearly cost
  /// and a monthly one don't add up to anything.
  String _totals<T>(
    Iterable<T> items,
    SettingsProvider settings, {
    required double Function(T item) amount,
    required String Function(T item) currency,
    String Function(T item)? period,
  }) {
    final sums = <(String, String), double>{};
    for (final item in items) {
      final key = (currency(item), period?.call(item) ?? '');
      sums[key] = (sums[key] ?? 0) + amount(item);
    }
    return sums.entries
        .map((entry) {
          final (code, period) = entry.key;
          final total = settings.formatAmount(entry.value, currency: code);
          return period.isEmpty ? total : '$total · $period';
        })
        .join('\n');
  }

  /// The list of the selected tab.
  Widget _buildSelectedContent(
    int index,
    bool isDarkTheme,
    ActivityPageProvider provider,
  ) {
    switch (index) {
      case 0:
        return _buildActivityFuelLogs(isDarkTheme: isDarkTheme);
      case 1:
        return _buildActivityOdometerLogs(isDarkTheme: isDarkTheme);
      case 2:
        return _buildActivityServiceLogs(isDarkTheme: isDarkTheme);
      case 3:
        return _buildActivityContractsLogs(isDarkTheme: isDarkTheme);
      default:
        return Container();
    }
  }

  Widget _buildActivityFuelLogs({required bool isDarkTheme}) {
    return Consumer<ActivityPageProvider>(
      builder: (context, provider, child) {
        if (provider.showFuelShimmer) {
          return Column(
            children: [
              Expanded(
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  separatorBuilder: (_, index) => const SizedBox(height: 12),
                  itemCount: 10,
                  itemBuilder: (_, index) {
                    return activityShimmerItem(context, isDarkTheme);
                  },
                ),
              ),
            ],
          );
        }

        final fuelLogData =
            provider.modelActivityFuelLog?.records ?? const <ServiceLog>[];
        final error = provider.fuelError;

        if (fuelLogData.isEmpty && error != null) {
          return _errorTab(provider, "Couldn't load the fuel logs", error);
        }

        if (fuelLogData.isEmpty) {
          return _emptyTab(
            title: provider.hasFuelTypesConfigured
                ? "No Fuel Records Available"
                : "No Fuel Service Types Set",
            filterCount: provider.activeFuelFilterCount,
            groupByLabel: provider.fuelGroupBy != FuelGroupBy.none
                ? provider.fuelGroupBy.label
                : null,
            onClear: provider.clearFuelFiltersAndReload,
            isSearching: provider.searchActivityText.text.isNotEmpty,

            /// Odoo has no fuel category, so on a database without its demo
            /// "Refueling" type the app can't tell which logs are fuel until
            /// someone says so. Say so, rather than leaving a bare empty list
            /// that looks like a sync failure.
            extra: provider.hasFuelTypesConfigured
                ? null
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      'Pick the service types this fleet uses for '
                      'refuelling in Settings > Fleet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: isDarkTheme ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ),
          );
        }

        final int activeFilterCount = provider.activeFuelFilterCount;
        final bool hasGroupBy = provider.fuelGroupBy != FuelGroupBy.none;

        return Column(
          children: [
            Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ActiveFiltersBadge(
                        count: activeFilterCount,
                        groupByPillVisible: hasGroupBy,
                      ),
                      if (activeFilterCount > 0 && hasGroupBy)
                        const SizedBox(width: 8),
                      if (hasGroupBy) _groupByPill(provider.fuelGroupBy.label),
                    ],
                  ),
                ),
                const Spacer(),
                fuelPaginationWidget(provider, isDarkTheme),
              ],
            ),
            if (error != null) _staleNotice(provider, error, isDarkTheme),
            const SizedBox(height: 10),
            Expanded(
              child: hasGroupBy
                  ? _buildGroupedList(
                      isDarkTheme: isDarkTheme,
                      grouped: provider.groupedFuelLogs,
                      icon: HugeIcons.strokeRoundedFuelStation,
                      itemLabel: 'log',
                      itemBuilder: (item) => _buildFuelItem(item, isDarkTheme),
                      isPartial: provider.fuelTotalCount > fuelLogData.length,
                      groupTotal: (items, settings) => _totals(
                        items,
                        settings,
                        amount: (item) => item.amount,
                        currency: (item) => item.currency,
                      ),
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                      itemCount: fuelLogData.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        return _buildFuelItem(fuelLogData[index], isDarkTheme);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  /// Heading for a log card: the record's own name (the contract's name, the
  /// service/fuel type, the odometer entry's name) as Odoo's lists show it,
  /// falling back to the generic [fallback] only when it's blank.
  String _logTitle(String name, String fallback) {
    final text = name.trim();
    return (text.isEmpty || text == '-') ? fallback : text;
  }

  /// A single fuel-log card, shared by the flat list and the grouped
  /// tiles so loading/loaded/grouped states all render identically.
  Widget _buildFuelItem(ServiceLog fuelData, bool isDarkTheme) {
    return MoboCard(
      margin: EdgeInsets.zero,
      softShadow: true,
      padding: const EdgeInsets.all(12.0),
      onTap: () {
        /// The edit page refreshes this same `ActivityPageProvider`
        /// instance itself on save (it's an app-wide singleton, see
        /// main.dart).
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddServiceFuelLogPage(logId: fuelData.id),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          buildText(
            text: _logTitle(fuelData.serviceType, "Fuel Log"),
            fontSize: 16,
            color: AllDesigns.appColor,
            fontWeight: FontWeight.bold,
            letterSpacing: 0,
          ),
          const SizedBox(height: 10),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedCalendar03,
            keyText: "Date: ",
            valueText: AppDate.fromString(fuelData.date),
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedUser,
            keyText: "Driver: ",
            valueText: fuelData.purchaser,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedCar05,
            keyText: "Vehicle: ",
            valueText: fuelData.vehicle,
            isDarkTheme: isDarkTheme,
          ),

          const SizedBox(height: 5),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedBuilding03,
            keyText: "Vendor: ",
            valueText: fuelData.vendor,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 20),
          Consumer<SettingsProvider>(
            builder: (context, settings, _) {
              return safeLabelValueRow(
                label: "Total Amount",
                value: settings.formatAmount(
                  fuelData.amount,
                  currency: fuelData.currency,
                ),
                labelFontSize: 15,
                valueFontSize: 15,
                labelWeight: FontWeight.w700,
                valueWeight: FontWeight.w700,
                isDarkTheme: isDarkTheme,
              );
            },
          ),
          const SizedBox(height: 5),
        ],
      ),
    );
  }

  Widget servicePaginationWidget(
    ActivityPageProvider provider,
    bool isDarkTheme,
  ) {
    if (provider.serviceTotalCount == 0) return const SizedBox();
    return activityPaginationBase(
      showArrows: provider.serviceTotalCount > provider.servicePageSize,
      text:
          '${provider.serviceStartIndex}-${provider.serviceEndIndex}/${provider.serviceTotalCount}',
      canGoPrevious: provider.canServicePrevious,
      onPrevious: provider.previousServicePage,
      canGoNext: provider.canServiceNext,
      onNext: provider.nextServicePage,
      isDarkTheme: isDarkTheme,
    );
  }

  /// The "41-80/123" counter with its arrows.
  Widget activityPaginationBase({
    required String text,
    required bool canGoPrevious,
    required VoidCallback? onPrevious,
    required bool canGoNext,
    required VoidCallback? onNext,
    required bool isDarkTheme,
    required bool showArrows,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        PaginationControls(
          showArrows: showArrows,
          isDark: isDarkTheme,
          paginationText: text,
          canGoToPreviousPage: canGoPrevious,
          onPreviousPage: onPrevious ?? () {},
          canGoToNextPage: canGoNext,
          onNextPage: onNext ?? () {},
        ),
      ],
    );
  }

  Widget contractPaginationWidget(
    ActivityPageProvider provider,
    bool isDarkTheme,
  ) {
    if (provider.contractTotalCount == 0) return const SizedBox();

    return activityPaginationBase(
      showArrows: provider.contractTotalCount > provider.contractPageSize,
      text:
          '${provider.contractStartIndex}-${provider.contractEndIndex}/${provider.contractTotalCount}',
      canGoPrevious: provider.canContractPrevious,
      onPrevious: provider.previousContractPage,
      canGoNext: provider.canContractNext,
      onNext: provider.nextContractPage,
      isDarkTheme: isDarkTheme,
    );
  }

  Widget fuelPaginationWidget(ActivityPageProvider provider, bool isDarkTheme) {
    if (provider.fuelTotalCount == 0) return const SizedBox();
    return activityPaginationBase(
      showArrows: provider.fuelTotalCount > provider.fuelPageSize,
      text:
          '${provider.fuelStartIndex}-${provider.fuelEndIndex}/${provider.fuelTotalCount}',
      canGoPrevious: provider.canFuelPrevious,
      onPrevious: provider.previousFuelPage,
      canGoNext: provider.canFuelNext,
      onNext: provider.nextFuelPage,
      isDarkTheme: isDarkTheme,
    );
  }

  Widget _buildActivityOdometerLogs({required bool isDarkTheme}) {
    return Consumer<ActivityPageProvider>(
      builder: (context, provider, child) {
        if (provider.showOdometerShimmer) {
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemCount: 10,
            itemBuilder: (_, __) => activityShimmerItem(context, isDarkTheme),
          );
        }

        final odometerData =
            provider.modelActivityOdometerLog?.records ??
            const <OdometerLogItem>[];
        final error = provider.odometerError;

        if (odometerData.isEmpty && error != null) {
          return _errorTab(provider, "Couldn't load the odometer logs", error);
        }

        if (odometerData.isEmpty) {
          return _emptyTab(
            title: "No Odometer Records Available",
            filterCount: provider.activeOdometerFilterCount,
            groupByLabel: provider.odometerGroupBy != OdometerGroupBy.none
                ? provider.odometerGroupBy.label
                : null,
            onClear: provider.clearOdometerFiltersAndReload,
            isSearching: provider.searchActivityText.text.isNotEmpty,
          );
        }

        final int activeFilterCount = provider.activeOdometerFilterCount;
        final bool hasGroupBy =
            provider.odometerGroupBy != OdometerGroupBy.none;

        return Column(
          children: [
            Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ActiveFiltersBadge(
                        count: activeFilterCount,
                        groupByPillVisible: hasGroupBy,
                      ),
                      if (activeFilterCount > 0 && hasGroupBy)
                        const SizedBox(width: 8),
                      if (hasGroupBy)
                        _groupByPill(provider.odometerGroupBy.label),
                    ],
                  ),
                ),
                const Spacer(),
                odometerPaginationWidget(provider, isDarkTheme),
              ],
            ),
            if (error != null) _staleNotice(provider, error, isDarkTheme),
            const SizedBox(height: 10),

            Expanded(
              child: hasGroupBy
                  ? _buildGroupedList(
                      isDarkTheme: isDarkTheme,
                      grouped: provider.groupedOdometerLogs,
                      icon: HugeIcons.strokeRoundedDashboardSpeed02,
                      itemLabel: 'log',
                      itemBuilder: (item) =>
                          _buildOdometerItem(item, isDarkTheme),
                      isPartial:
                          provider.odometerTotalCount > odometerData.length,

                      /// No per-group total here — unlike cost/amount
                      /// fields, summing raw odometer readings across a
                      /// group isn't a meaningful figure.
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                      itemCount: odometerData.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        return _buildOdometerItem(
                          odometerData[index],
                          isDarkTheme,
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  /// A single odometer-log card, shared by the flat list and the
  /// grouped tiles so loading/loaded/grouped states all render identically.
  Widget _buildOdometerItem(OdometerLogItem odometer, bool isDarkTheme) {
    return MoboCard(
      margin: EdgeInsets.zero,
      softShadow: true,
      padding: const EdgeInsets.all(12.0),
      onTap: () {
        /// The edit page refreshes this same `ActivityPageProvider`
        /// instance itself on save (it's an app-wide singleton, see
        /// main.dart), so there's nothing to do with the pop result here.
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddOdometerLogPage(logId: odometer.id),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          buildText(
            text: _logTitle(odometer.name, "Odometer Log"),
            fontSize: 16,
            color: AllDesigns.appColor,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
          const SizedBox(height: 10),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedCalendar03,
            keyText: "Date: ",
            valueText: AppDate.fromString(odometer.date),
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),
          const SizedBox(height: 5),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedUser,
            keyText: "Driver: ",
            valueText: odometer.driver.name,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),

          buildRowWidget(
            icon: HugeIcons.strokeRoundedCar05,
            keyText: "Vehicle: ",
            valueText: odometer.vehicle.name,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),

          buildRowWidget(
            icon: HugeIcons.strokeRoundedDashboardSpeed02,
            keyText: "Odometer Value: ",
            valueText: "${odometer.value} (${odometer.unit})",
            isDarkTheme: isDarkTheme,
          ),

          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildActivityServiceLogs({required bool isDarkTheme}) {
    return Consumer<ActivityPageProvider>(
      builder: (context, provider, child) {
        final int activeFilterCount = provider.activeServiceFilterCount;
        final bool hasGroupBy = provider.serviceGroupBy != ServiceGroupBy.none;
        final serviceData =
            provider.modelActivityServiceLog?.records ??
            const <ServiceFuelLogItem>[];
        final error = provider.serviceError;

        return Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ActiveFiltersBadge(
                        count: activeFilterCount,
                        groupByPillVisible: hasGroupBy,
                      ),
                      if (activeFilterCount > 0 && hasGroupBy)
                        const SizedBox(width: 8),
                      if (hasGroupBy)
                        _groupByPill(provider.serviceGroupBy.label),
                    ],
                  ),
                ),
                servicePaginationWidget(provider, isDarkTheme),
              ],
            ),
            if (error != null &&
                serviceData.isNotEmpty &&
                !provider.showServiceShimmer)
              _staleNotice(provider, error, isDarkTheme),
            const SizedBox(height: 10),
            Expanded(
              child: _buildServiceBody(
                context: context,
                provider: provider,
                serviceData: serviceData,
                isDarkTheme: isDarkTheme,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildServiceBody({
    required BuildContext context,
    required ActivityPageProvider provider,
    required List<ServiceFuelLogItem> serviceData,
    required bool isDarkTheme,
  }) {
    if (provider.showServiceShimmer) {
      return ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 10,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => activityShimmerItem(context, isDarkTheme),
      );
    }

    final error = provider.serviceError;
    if (serviceData.isEmpty && error != null) {
      return _errorTab(provider, "Couldn't load the service logs", error);
    }

    if (serviceData.isEmpty) {
      return _emptyTab(
        title: "No Service Records Available",
        filterCount: provider.activeServiceFilterCount,
        groupByLabel: provider.serviceGroupBy != ServiceGroupBy.none
            ? provider.serviceGroupBy.label
            : null,
        onClear: provider.clearServiceFiltersAndReload,
        isSearching: provider.searchActivityText.text.isNotEmpty,
        showFilterRow: false,
      );
    }

    if (provider.serviceGroupBy != ServiceGroupBy.none) {
      return _buildGroupedList(
        isDarkTheme: isDarkTheme,
        grouped: provider.groupedServiceLogs,
        icon: HugeIcons.strokeRoundedPowerService,
        itemLabel: 'log',
        itemBuilder: (item) => _buildServiceItem(item, isDarkTheme),
        isPartial: provider.serviceTotalCount > serviceData.length,
        groupTotal: (items, settings) => _totals(
          items,
          settings,
          amount: (item) => item.amount,
          currency: (item) => item.currency,
        ),
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
      itemCount: serviceData.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final service = serviceData[index];
        return _buildServiceItem(service, isDarkTheme);
      },
    );
  }

  Widget _buildServiceItem(ServiceFuelLogItem service, bool isDarkTheme) {
    return MoboCard(
      margin: EdgeInsets.zero,
      softShadow: true,
      padding: const EdgeInsets.all(12.0),
      onTap: () {
        /// The edit page refreshes this same `ActivityPageProvider`
        /// instance itself on save (it's an app-wide singleton, see
        /// main.dart).
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddServiceFuelLogPage(logId: service.id),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          buildText(
            text: _logTitle(service.serviceType.name, "Service Log"),
            fontSize: 16,
            color: AllDesigns.appColor,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
          const SizedBox(height: 10),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedCalendar03,
            keyText: "Date: ",
            valueText: AppDate.fromString(service.date),
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedNotebook02,
            keyText: "Description: ",
            valueText: service.description,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),

          buildRowWidget(
            icon: HugeIcons.strokeRoundedPowerService,
            keyText: "Service Type: ",
            valueText: service.serviceType.name,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),

          buildRowWidget(
            icon: HugeIcons.strokeRoundedCar05,
            keyText: "Vehicle: ",
            valueText: service.vehicle.name,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),

          buildRowWidget(
            icon: HugeIcons.strokeRoundedUser,
            keyText: "Driver: ",
            valueText: service.purchaser.name,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),

          buildRowWidget(
            icon: HugeIcons.strokeRoundedBuilding03,
            keyText: "Vendor: ",
            valueText: service.vendor.name,
            isDarkTheme: isDarkTheme,
          ),

          const SizedBox(height: 20),

          Consumer<SettingsProvider>(
            builder: (context, settings, _) {
              return safeLabelValueRow(
                label: "Total Amount",
                value: settings.formatAmount(
                  service.amount,
                  currency: service.currency,
                ),
                isDarkTheme: isDarkTheme,
                labelFontSize: 15,
                valueFontSize: 15,
                labelWeight: FontWeight.w700,
                valueWeight: FontWeight.w700,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildActivityContractsLogs({required bool isDarkTheme}) {
    return Consumer<ActivityPageProvider>(
      builder: (context, provider, child) {
        final int activeFilterCount = provider.activeContractFilterCount;
        final bool hasGroupBy =
            provider.contractGroupBy != ContractGroupBy.none;
        final contractData =
            provider.modelActivityContractLog?.records ??
            const <VehicleContractItem>[];
        final error = provider.contractError;

        return Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ActiveFiltersBadge(
                        count: activeFilterCount,
                        groupByPillVisible: hasGroupBy,
                      ),
                      if (activeFilterCount > 0 && hasGroupBy)
                        const SizedBox(width: 8),
                      if (hasGroupBy)
                        _groupByPill(provider.contractGroupBy.label),
                    ],
                  ),
                ),
                contractPaginationWidget(provider, isDarkTheme),
              ],
            ),
            if (error != null &&
                contractData.isNotEmpty &&
                !provider.showContractShimmer)
              _staleNotice(provider, error, isDarkTheme),

            const SizedBox(height: 10),

            Expanded(
              child: _buildContractBody(
                context: context,
                provider: provider,
                contractData: contractData,
                isDarkTheme: isDarkTheme,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildContractBody({
    required BuildContext context,
    required ActivityPageProvider provider,
    required List<VehicleContractItem> contractData,
    required bool isDarkTheme,
  }) {
    if (provider.showContractShimmer) {
      return ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 10,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => activityShimmerItem(context, isDarkTheme),
      );
    }

    final error = provider.contractError;
    if (contractData.isEmpty && error != null) {
      return _errorTab(provider, "Couldn't load the contracts", error);
    }

    if (contractData.isEmpty) {
      return _emptyTab(
        title: "No Contract Records Available",
        filterCount: provider.activeContractFilterCount,
        groupByLabel: provider.contractGroupBy != ContractGroupBy.none
            ? provider.contractGroupBy.label
            : null,
        onClear: provider.clearContractFiltersAndReload,
        isSearching: provider.searchActivityText.text.isNotEmpty,
        showFilterRow: false,
      );
    }

    if (provider.contractGroupBy != ContractGroupBy.none) {
      return _buildGroupedList(
        isDarkTheme: isDarkTheme,
        grouped: provider.groupedContractLogs,
        icon: HugeIcons.strokeRoundedFileValidation,
        itemLabel: 'contract',
        itemBuilder: (item) => _buildContractItem(item, isDarkTheme),
        isPartial: provider.contractTotalCount > contractData.length,
        groupTotal: (items, settings) => _totals(
          /// A contract set to "No" has no recurring cost, whatever amount is
          /// left in the field.
          items.where((c) => c.costFrequency != ContractCostFrequency.none),
          settings,
          amount: (item) => item.costGenerated,
          currency: (item) => item.currency,
          period: (item) => ContractCostFrequency.label(item.costFrequency),
        ),
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
      itemCount: contractData.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final contract = contractData[index];
        return _buildContractItem(contract, isDarkTheme);
      },
    );
  }

  Widget _buildContractItem(VehicleContractItem contract, bool isDarkTheme) {
    return MoboCard(
      margin: EdgeInsets.zero,
      softShadow: true,
      padding: const EdgeInsets.all(12.0),
      onTap: () {
        /// The edit page refreshes this same `ActivityPageProvider`
        /// instance itself on save (it's an app-wide singleton, see
        /// main.dart).
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddContractsLogPage(logId: contract.id),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          buildText(
            text: _logTitle(contract.name, "Contract Log"),
            fontSize: 16,
            color: AllDesigns.appColor,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
          const SizedBox(height: 10),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedCalendar03,
            keyText: "Start Date: ",
            valueText: AppDate.fromString(contract.startDate),
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),
          buildRowWidget(
            icon: HugeIcons.strokeRoundedCalendar03,
            keyText: "Expiration Date: ",
            valueText: AppDate.fromString(contract.expirationDate),
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),

          buildRowWidget(
            icon: HugeIcons.strokeRoundedCar05,
            keyText: "Vehicle: ",
            valueText: contract.vehicle.name,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),

          buildRowWidget(
            icon: HugeIcons.strokeRoundedBuilding03,
            keyText: "Vendor: ",
            valueText: contract.insurer.name,
            isDarkTheme: isDarkTheme,
          ),
          const SizedBox(height: 5),

          buildRowWidget(
            icon: HugeIcons.strokeRoundedUser,
            keyText: "Driver: ",
            valueText: contract.purchaser.name,
            isDarkTheme: isDarkTheme,
          ),

          const SizedBox(height: 20),

          Consumer<SettingsProvider>(
            builder: (context, settings, _) {
              final cost = settings.formatAmount(
                contract.costGenerated,
                currency: contract.currency,
              );
              final frequency = ContractCostFrequency.label(
                contract.costFrequency,
              );
              return safeLabelValueRow(
                label: "Recurring Cost",
                value: frequency.isEmpty ? cost : '$cost · $frequency',
                labelFontSize: 15,
                valueFontSize: 15,
                labelWeight: FontWeight.w700,
                valueWeight: FontWeight.w700,
                isDarkTheme: isDarkTheme,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget odometerPaginationWidget(
    ActivityPageProvider provider,
    bool isDarkTheme,
  ) {
    if (provider.odometerTotalCount == 0) return const SizedBox();

    return activityPaginationBase(
      showArrows: provider.odometerTotalCount > provider.odometerPageSize,
      text:
          '${provider.odometerStartIndex}-${provider.odometerEndIndex}/${provider.odometerTotalCount}',
      canGoPrevious: provider.canOdometerPrevious,
      onPrevious: provider.previousOdometerPage,
      canGoNext: provider.canOdometerNext,
      onNext: provider.nextOdometerPage,
      isDarkTheme: isDarkTheme,
    );
  }

  /// Create actions — a speed dial (2+ actions), via [MoboFab].
  Widget _buildSpeedDial(BuildContext context, bool isDarkTheme) {
    return MoboFab(
      isDark: isDarkTheme,
      actions: [
        MoboFabAction(
          icon: HugeIcons.strokeRoundedFuelStation,
          label: 'Create Fuel/Service Log',
          onTap: () => widget.vehicleId == null
              ? Navigator.pushNamed(context, '/addFuelLog')
              : Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        AddServiceFuelLogPage(vehicleId: widget.vehicleId),
                  ),
                ),
        ),
        MoboFabAction(
          icon: HugeIcons.strokeRoundedDashboardSpeed02,
          label: 'Create Odometer Log',
          onTap: () => widget.vehicleId == null
              ? Navigator.pushNamed(context, '/addOdometerLog')
              : Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        AddOdometerLogPage(vehicleId: widget.vehicleId),
                  ),
                ),
        ),
        MoboFabAction(
          icon: HugeIcons.strokeRoundedAgreement01,
          label: 'Create Contract Log',
          onTap: () => widget.vehicleId == null
              ? Navigator.pushNamed(context, '/addContractLog')
              : Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        AddContractsLogPage(vehicleId: widget.vehicleId),
                  ),
                ),
        ),
      ],
    );
  }

  /// One line of a log card: icon, label and value.
  Widget buildRowWidget({
    required String? keyText,
    required String? valueText,
    required List<List<dynamic>> icon,
    required bool isDarkTheme,
  }) {
    return Row(
      children: [
        Row(
          children: [
            HugeIcon(
              icon: icon,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade700Color,
              size: 15,
            ),
            const SizedBox(width: 8),
            buildText(
              text: keyText,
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
              fontWeight: FontWeight.w400,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }

  /// Label on the left, value on the right, neither pushing the other out.
  Widget safeLabelValueRow({
    required String label,
    required String value,
    required bool isDarkTheme,
    double labelFontSize = 13,
    double valueFontSize = 13,
    FontWeight labelWeight = FontWeight.w400,
    FontWeight valueWeight = FontWeight.w400,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: labelFontSize,
              fontWeight: labelWeight,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.blackColor,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: valueFontSize,
              fontWeight: valueWeight,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.blackColor,
            ),
          ),
        ),
      ],
    );
  }

  /// Same card shell AND layout as the real activity log cards (radius,
  /// border, shadow, padding, title+badge header row followed by stacked
  /// detail lines) so loading and loaded states don't visually jump. The
  /// real cards (`_buildServiceItem`/`_buildContractItem`/the fuel and
  /// odometer item builders) have no avatar or icon circle — just a title
  /// row with a date badge, then a handful of label/value detail lines —
  /// so this skeleton doesn't invent one either.
  ///
  /// Only the bone shapes are wrapped in shimmer, not the card itself,
  /// which otherwise erases the contrast between the card's own background
  /// and the placeholder shapes (both ending up the same flat color leaves
  /// one undifferentiated block instead of a recognizable skeleton).
  Widget activityShimmerItem(BuildContext context, bool isDarkTheme) {
    final size = MediaQuery.of(context).size;
    final baseColor = isDarkTheme
        ? AllDesigns.greyShade700Color
        : Colors.grey.shade300;
    final highlightColor = isDarkTheme
        ? AllDesigns.greyShade600Color
        : Colors.grey.shade100;

    Widget line({required double height, required double width}) {
      return Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
        ),
      );
    }

    return MoboCard(
      margin: EdgeInsets.zero,
      softShadow: true,
      padding: const EdgeInsets.all(12),
      child: Shimmer.fromColors(
        baseColor: baseColor,
        highlightColor: highlightColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            /// Title + date-badge header row.
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                line(height: 16, width: size.width * 0.3),
                Container(
                  height: 24,
                  width: size.width * 0.22,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            /// Label/value detail rows.
            line(height: 13, width: double.infinity),
            const SizedBox(height: 8),
            line(height: 13, width: size.width * 0.55),
            const SizedBox(height: 8),
            line(height: 13, width: size.width * 0.65),
            const SizedBox(height: 8),
            line(height: 13, width: size.width * 0.4),
            const SizedBox(height: 16),

            /// Total-amount row, right-aligned like the real card's.
            Align(
              alignment: Alignment.centerRight,
              child: line(height: 15, width: size.width * 0.25),
            ),
          ],
        ),
      ),
    );
  }
}
