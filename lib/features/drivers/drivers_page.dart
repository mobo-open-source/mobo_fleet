import 'package:mobo_projects/shared/widgets/badges/group_by_pill.dart';
import 'package:mobo_projects/shared/widgets/cards/shadow_bleed.dart';
import 'dart:typed_data';
import 'package:mobo_projects/shared/widgets/sheets/adaptive_sheet.dart';
import 'package:flutter/material.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_fab.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_view.dart';
import 'package:mobo_projects/features/drivers/add_driver_page.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import 'drivers_filter_bottom_sheet.dart';
import 'drivers_page_provider.dart';
import 'package:mobo_projects/core/utils/responsive_utils.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_field.dart';
import 'package:mobo_projects/shared/widgets/pagination/pagination_controls.dart';
import 'package:mobo_projects/shared/widgets/group_by/app_group_expansion_tile.dart';
import 'package:mobo_projects/shared/widgets/group_by/group_expansion_header.dart';
import 'package:mobo_projects/shared/widgets/badges/active_filters_badge.dart';
import 'package:mobo_projects/shared/widgets/empty_state.dart';
import 'package:mobo_projects/shared/widgets/list_empty_state.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';

/// The searchable list of drivers.
class DriversPage extends StatefulWidget {
  final bool skipPermissionGate;
  const DriversPage({super.key, this.skipPermissionGate = false});

  @override
  State<DriversPage> createState() => _DriversPageState();
}

class _DriversPageState extends State<DriversPage> {
  /// Per-group collapse state for the grouped list view — keyed by group
  /// label, defaulting to expanded (a group missing here reads as `true`
  /// via `??` at each call site) so a newly-appeared group (a filter/group-by
  /// change, a refresh) starts open rather than needing an explicit entry.
  final Map<String, bool> _expandedGroups = {};

  Future<void> _onRefresh() async {
    await context.read<DriversPageProvider>().fetchDrivers();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!widget.skipPermissionGate) {
        /// Not answered yet on a cold start; reading it too early would leave
        /// the list on its skeleton.
        final perm = context.read<FleetPermissionProvider>();
        await perm.ensurePermissionChecked();
        if (!mounted || !perm.canAccessFleet) return;
      }
      if (mounted) context.read<DriversPageProvider>().fetchDrivers();
    });
  }

  @override
  Widget build(BuildContext context) {
    return widget.skipPermissionGate
        ? _buildContentPage(context)
        : FleetPermissionView(
            pageName: "DriversPage",
            child: _buildContentPage(context),
          );
  }

  /// Drivers page
  Widget _buildContentPage(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return Consumer<DriversPageProvider>(
      builder: (context, provider, child) {
        return Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ResponsiveUtils.constrainedContent(
              context,
              Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MoboSearchField(
                    key: const Key('driver_search_field'),
                    controller: provider.driverSearchFilterController,
                    hintText: "Search drivers...",
                    onChanged: provider.updateDriverSearch,
                    onFilterTap: () => _buildFilterBottomSheet(
                      context: context,
                      isDarkTheme: isDarkTheme,
                    ),
                    onClear: () => provider.updateDriverSearch(""),
                  ),
                  const SizedBox(height: 10),

                  /// Same slot as the vehicles page (search → 10 → filter/
                  /// pagination row → 10 → list) so the list starts at the
                  /// same position on both tabs, and doesn't jump when the
                  /// loading skeleton gives way to data.
                  if (!(provider.isInitialLoad ||
                      (provider.isLoading &&
                          provider.modelDriverLists == null)))
                    paginationWidget(context, provider, isDarkTheme),
                  const SizedBox(height: 10),
                  Expanded(
                    child: () {
                      if (provider.isInitialLoad) {
                        return ShadowBleed(
                          child: _driversShimmerList(isDarkTheme: isDarkTheme),
                        );
                      }

                      if (provider.isLoading &&
                          provider.modelDriverLists == null) {
                        return ShadowBleed(
                          child: _driversShimmerList(isDarkTheme: isDarkTheme),
                        );
                      }

                      final loadError = provider.loadError;
                      if (loadError != null && !provider.isLoading) {
                        return Center(
                          child: SingleChildScrollView(
                            child: EmptyState(
                              title: "Couldn't load the drivers",
                              subtitle: loadError,
                              lottieAsset: 'assets/lotties/empty ghost.json',
                              actionLabel: 'Retry',
                              onAction: _onRefresh,
                            ),
                          ),
                        );
                      }

                      if (provider.modelDriverLists == null ||
                          provider.modelDriverLists!.records.isEmpty) {
                        return RefreshIndicator(
                          onRefresh: _onRefresh,
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.of(context).size.height * 0.6,
                                child: ListEmptyState(
                                  title: "No Drivers Available",
                                  hasFilters:
                                      provider.activeFiltersCount > 0 ||
                                      provider.isSearching ||
                                      provider.groupBy != DriverGroupBy.none,
                                  onClearAll: provider.clearAllFilter,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return RefreshIndicator(
                        onRefresh: _onRefresh,
                        child: ShadowBleed(
                          child: provider.groupBy != DriverGroupBy.none
                              ? _buildGroupedDriversList(
                                  context,
                                  provider,
                                  isDarkTheme,
                                )
                              : _driverWidgetList(
                                  provider: provider,
                                  isDarkTheme: isDarkTheme,
                                ),
                        ),
                      );
                    }(),
                  ),
                ],
              ),
            ),
          ),
          floatingActionButton: Consumer<FleetPermissionProvider>(
            builder: (context, perm, _) {
              if (!perm.isFleetAdmin) {
                return const SizedBox.shrink();
              }

              /// Hidden while the shimmer skeleton is showing (initial load,
              /// or a refetch with no data on screen yet) so it doesn't
              /// float over it — reappears once the real list or the empty
              /// state is on screen.
              final bool isShimmering =
                  provider.isInitialLoad ||
                  (provider.isLoading && provider.modelDriverLists == null);
              if (isShimmering) {
                return const SizedBox.shrink();
              }
              return MoboFab(
                actions: [
                  MoboFabAction(
                    icon: HugeIcons.strokeRoundedUserAdd01,
                    label: 'Create Driver',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AddDriverPage()),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  /// Widget Pagination — plus the active filter/group-by badges shown
  /// alongside it, mirroring [VehiclesPage]'s filter+pagination row.
  Widget paginationWidget(
    BuildContext context,
    DriversPageProvider provider,
    bool isDarkTheme,
  ) {
    final bool hasFilters = provider.selectedFilters.isNotEmpty;
    final bool hasGroupBy = provider.groupBy != DriverGroupBy.none;

    /// Stays visible on an empty result while a filter/group-by is active, so
    /// the badge doesn't vanish along with the list.
    if (provider.totalCount == 0 && !hasFilters && !hasGroupBy) {
      return const SizedBox();
    }

    return Row(
      children: [
        if (hasFilters || hasGroupBy)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasFilters)
                ActiveFiltersBadge(
                  count: provider.activeFiltersCount,
                  groupByPillVisible: hasGroupBy,
                ),
              if (hasFilters && hasGroupBy) const SizedBox(width: 8),
              if (hasGroupBy) GroupByPill(label: provider.groupBy.label),
            ],
          )
        else
          /// Same 10px inset as [VehiclesPage]'s row, so the two lists' filter
          /// rows line up.
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: buildText(
              text: "No filters applied",
              fontSize: 12,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.blackColor,
              fontWeight: FontWeight.w400,
              letterSpacing: 0,
            ),
          ),
        const Spacer(),

        /// The count always shows; the arrows only once there's more than one
        /// page to move through (a list that fits one page never needs prev/next).
        if (provider.totalCount > 0)
          PaginationControls(
            showArrows: provider.totalCount > provider.pageSize,
            isDark: isDarkTheme,
            paginationText:
                '${provider.startIndex}-${provider.endIndex}/${provider.totalCount}',
            canGoToPreviousPage:
                provider.canGoPrevious && !provider.isPageChanging,
            onPreviousPage: provider.previousPage,
            canGoToNextPage: provider.canGoNext && !provider.isPageChanging,
            onNextPage: provider.nextPage,
          ),
      ],
    );
  }

  void _buildFilterBottomSheet({
    required BuildContext context,
    required bool isDarkTheme,
  }) {
    showAdaptiveSheet<void>(
      context: context,
      dismissible: false,
      builder: (isDialog) => DriversFilterBottomSheet(
        isDarkTheme: isDarkTheme,
        isDialog: isDialog,
      ),
    );
  }

  /// Grouped rendering for [DriversPageProvider.groupedDrivers] — one
  /// collapsible [AppGroupExpansionTile] per group, each holding the same
  /// [_driverListCard] cards the flat list uses.
  Widget _buildGroupedDriversList(
    BuildContext context,
    DriversPageProvider provider,
    bool isDarkTheme,
  ) {
    final grouped = provider.groupedDrivers;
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
        ...sortedKeys.map((key) {
          final driversInGroup = grouped[key]!;
          final isExpanded = _expandedGroups[key] ?? true;
          return AppGroupExpansionTile(
            label: key,
            count: driversInGroup.length,
            itemLabel: 'driver',
            isDark: isDarkTheme,
            isExpanded: isExpanded,
            icon: HugeIcons.strokeRoundedUserGroup,
            onToggle: () {
              setState(() => _expandedGroups[key] = !isExpanded);
            },
            children: driversInGroup.map((driver) {
              final Uint8List? driverImage = provider.decodeBase64Image(
                driver.avatar128,
              );
              final ImageProvider? imageProvider = provider.safeMemoryImage(
                driverImage,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _driverListCard(
                  context: context,
                  driver: driver,
                  imageProvider: imageProvider,
                  isDarkTheme: isDarkTheme,
                ),
              );
            }).toList(),
          );
        }),
      ],
    );
  }

  /// Widget Shimmer Drivers
  Widget _driversShimmerList({required bool isDarkTheme}) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),

      /// Horizontal margin comes from the page's own outer padding, so the
      /// list's edges line up with the search field and pagination row
      /// above it. Bottom padding clears the floating "Add driver" button,
      /// which floats above the list rather than reserving its own space
      /// in it.
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
      itemCount: 8,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        /// Same card shell as the real `_driverListCard` (radius, border,
        /// shadow, padding, avatar size) so loading and loaded states don't
        /// visually jump — only the bone shapes inside shimmer, not the
        /// card itself, which otherwise erases the contrast between the
        /// card's own background and the placeholder shapes (both would
        /// end up the same flat white, leaving one undifferentiated block
        /// instead of a recognizable avatar + text-line skeleton).
        return MoboCard(
          softShadow: true,
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.all(12),
          child: Shimmer.fromColors(
            baseColor: isDarkTheme
                ? AllDesigns.greyShade700Color
                : Colors.grey.shade300,
            highlightColor: isDarkTheme
                ? AllDesigns.greyShade600Color
                : Colors.grey.shade100,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 15,
                        width: MediaQuery.of(context).size.width * 0.4,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 13,
                        width: MediaQuery.of(context).size.width * 0.3,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 13,
                        width: MediaQuery.of(context).size.width * 0.5,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Widget Drivers List
  Widget _driverWidgetList({
    required DriversPageProvider provider,
    required bool isDarkTheme,
  }) {
    if (provider.totalCount == 0) return const SizedBox();

    final drivers = provider.modelDriverLists?.records ?? [];

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),

      /// Horizontal margin comes from the page's own outer padding, so the
      /// list's edges line up with the search field and pagination row
      /// above it. Bottom padding clears the floating "Add driver" button,
      /// which floats above the list rather than reserving its own space
      /// in it.
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
      itemCount: drivers.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final driver = drivers[index];

        final Uint8List? driverImage = provider.decodeBase64Image(
          driver.avatar128,
        );

        final ImageProvider? imageProvider = provider.safeMemoryImage(
          driverImage,
        );

        return _driverListCard(
          context: context,
          driver: driver,
          imageProvider: imageProvider,
          isDarkTheme: isDarkTheme,
        );
      },
    );
  }

  /// Widget Driver Card
  Widget _driverListCard({
    required BuildContext context,
    required dynamic driver,
    required ImageProvider? imageProvider,
    required bool isDarkTheme,
  }) {
    final metaColor = isDarkTheme ? Colors.grey[300]! : Colors.grey[600]!;
    final name = driver?.completeName ?? "";

    return MoboCard(
      softShadow: true,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(12),
      onTap: () {
        Navigator.pushNamed(
          context,
          '/driverDetails',
          arguments: {
            'name': driver?.completeName ?? "",
            'phone': driver?.phone ?? "",
            'id': driver?.id ?? 0,
            'photo': driver.avatar128,
          },
        );
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipOval(
            child: imageProvider != null
                ? Image(
                    image: imageProvider,
                    width: 50,
                    height: 50,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _driverInitials(name: name),
                  )
                : _driverInitials(name: name),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AllDesigns.appColor,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  (driver?.phone?.isNotEmpty ?? false)
                      ? driver.phone
                      : 'No number available',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    fontStyle: (driver?.phone?.isNotEmpty ?? false)
                        ? FontStyle.normal
                        : FontStyle.italic,
                    color: (driver?.phone?.isNotEmpty ?? false)
                        ? metaColor
                        : metaColor.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  (driver?.email?.isNotEmpty ?? false)
                      ? driver.email
                      : 'No mail available',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    fontStyle: (driver?.email?.isNotEmpty ?? false)
                        ? FontStyle.normal
                        : FontStyle.italic,
                    color: (driver?.email?.isNotEmpty ?? false)
                        ? metaColor
                        : metaColor.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Circular initials fallback for a driver with no (or a broken) avatar —
  /// first letter of the first two words of their name, matching the
  /// person-card avatar treatment used across the app.
  Widget _driverInitials({required String name}) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: AllDesigns.appColor.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AllDesigns.appColor,
        ),
      ),
    );
  }

  /// Widget Search bar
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
}
