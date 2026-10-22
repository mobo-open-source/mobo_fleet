import 'package:flutter/material.dart';
import 'package:mobo_projects/shared/widgets/sheets/adaptive_sheet.dart';
import 'package:mobo_projects/shared/widgets/buttons/mobo_fab.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:lottie/lottie.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/models/model_fleet_dashboard_vehicle_data.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_view.dart';
import 'package:mobo_projects/features/vehicles_details/edit_vehicles_details_page.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_page.dart';
import 'package:provider/provider.dart';
import 'vehicles_provider.dart';
import 'package:shimmer/shimmer.dart';
import 'package:mobo_projects/core/utils/responsive_utils.dart';
import 'package:mobo_projects/core/utils/safe_image_bytes.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_field.dart';
import 'package:mobo_projects/shared/widgets/pagination/pagination_controls.dart';
import 'package:mobo_projects/shared/widgets/group_by/app_group_expansion_tile.dart';
import 'package:mobo_projects/shared/widgets/group_by/group_expansion_header.dart';
import 'package:mobo_projects/shared/widgets/cards/mobo_card.dart';
import 'package:mobo_projects/shared/widgets/badges/active_filters_badge.dart';
import 'vehicles_filter_bottom_sheet.dart';

class VehiclesPage extends StatefulWidget {
  final bool skipPermissionGate;
  VehiclesPage({super.key, this.skipPermissionGate = false});

  @override
  State<VehiclesPage> createState() => _VehiclesPageState();
}

class _VehiclesPageState extends State<VehiclesPage> {
  /// Per-group collapse state for the grouped list view — keyed by group
  /// label, defaulting to expanded (a group missing here reads as `true`
  /// via `??` at each call site) so a newly-appeared group (a filter/group-by
  /// change, a refresh) starts open rather than needing an explicit entry.
  final Map<String, bool> _expandedGroups = {};

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!widget.skipPermissionGate) {
        final perm = context.read<FleetPermissionProvider>();

        /// A plain `if (!perm.canAccessFleet) return;` here races the
        /// permission RPCs on a cold start: if this page mounts before
        /// `ensurePermissionChecked()` (kicked off by the Dashboard tab)
        /// has resolved, `canAccessFleet` reads as its unresolved default
        /// (false) and the fetch below is skipped forever — the list is
        /// then stuck showing whatever `FleetPermissionView` renders while
        /// it waits, since nothing ever retries. Awaiting it here mirrors
        /// Dashboard's own (correct) pattern.
        await perm.ensurePermissionChecked();
        if (!mounted) return;
        if (!perm.canAccessFleet) return;
      }
      final provider = Provider.of<VehiclesProvider>(context, listen: false);
      provider.fetchVehiclesPageData();
    });
    // Review prompt is offered from the home shell (BottomNavigationBarPage).
  }

  @override
  Widget build(BuildContext context) {
    if (widget.skipPermissionGate) {
      return _buildPageContent(context);
    }
    return FleetPermissionView(
      pageName: "Vehicles",
      loadingWidget: _buildVehiclesLoadingShimmer(context),
      child: _buildPageContent(context),
    );
  }

  /// Stands in for the real list while the Fleet permission check is still
  /// in flight, so a cold app start reads as "shimmer, then data or empty
  /// state" instead of a bare spinner flashing before the real shimmer (§15).
  Widget _buildVehiclesLoadingShimmer(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ResponsiveUtils.constrainedContent(
          context,
          ListView.separated(
            padding: const EdgeInsets.fromLTRB(0, 14, 0, 88),
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemCount: 10,
            itemBuilder: (_, __) => vehicleShimmerItem(context, isDarkTheme),
          ),
        ),
      ),
    );
  }

  Widget _buildPageContent(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    Color mainWidgetColor = Theme.of(context).primaryColor;
    return Consumer<VehiclesProvider>(
      builder: (context, provider, child) {
        return Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ResponsiveUtils.constrainedContent(
              context,
              Column(
                children: [
                  /// Shared search bar: pill field + filter button beside it.
                  MoboSearchField(
                    key: const Key('test_case_vehicles_'),
                    filterButtonKey: const Key('vehiclesPage_filter_open_key'),
                    controller: provider.searchFilterController,
                    hintText: "Search vehicles...",
                    onChanged: provider.searchFilteredVehicles,
                    onFilterTap: () => buildBottomSheet(
                      context: context,
                      provider: provider,
                      mainWidgetColor: mainWidgetColor,
                      isDarkTheme: isDarkTheme,
                    ),
                    onClear: () => provider.searchFilteredVehicles(''),
                  ),
                  const SizedBox(height: 10),
                  _vehicleFilterPaginationWidget(
                    provider: provider,
                    isDarkTheme: isDarkTheme,
                  ),
                  const SizedBox(height: 10),

                  Expanded(
                    child: Builder(
                      builder: (_) {
                        if (provider.isLoading) {
                          return ListView.separated(
                            padding: const EdgeInsets.fromLTRB(0, 14, 0, 88),
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemCount: 10,
                            itemBuilder: (_, __) =>
                                vehicleShimmerItem(context, isDarkTheme),
                          );
                        }

                        if (provider.isClearingAllFields) {
                          return ListView.separated(
                            padding: const EdgeInsets.fromLTRB(0, 14, 0, 88),
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemCount: 10,
                            itemBuilder: (_, __) =>
                                vehicleShimmerItem(context, isDarkTheme),
                          );
                        }

                        if (provider.isFilterApplying) {
                          return ListView.separated(
                            padding: const EdgeInsets.fromLTRB(0, 14, 0, 88),
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemCount: 10,
                            itemBuilder: (_, __) =>
                                vehicleShimmerItem(context, isDarkTheme),
                          );
                        }

                        if (provider.filteredVehicles.isEmpty) {
                          return RefreshIndicator(
                            color: AllDesigns.appColor,
                            onRefresh: provider.refreshVehicles,
                            child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(
                                  height:
                                      MediaQuery.of(context).size.height * 0.6,
                                  child: Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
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
                                        buildText(
                                          text: "No Vehicles Available",
                                          fontSize: 18,
                                          color: isDarkTheme
                                              ? Colors.white
                                              : AllDesigns.blackColor,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0,
                                        ),
                                        const SizedBox(height: 10),
                                        buildText(
                                          text: "Try Adjusting your filters",
                                          fontSize: 14,
                                          color: isDarkTheme
                                              ? Colors.white
                                              : AllDesigns.greyShade600Color,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0,
                                        ),
                                        const SizedBox(height: 10),
                                        Consumer<VehiclesProvider>(
                                          builder: (context, provider, child) {
                                            return OutlinedButton(
                                              onPressed:
                                                  provider.clearAllFilter,
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    AllDesigns.appColor,
                                                minimumSize: Size.zero,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 24,
                                                      vertical: 12,
                                                    ),
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                                side: BorderSide(
                                                  color: AllDesigns.appColor,
                                                  width: 1.5,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                              ),
                                              child: const Text(
                                                "Clear All",
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }

                        if (provider.groupBy != VehicleGroupBy.none) {
                          return _buildGroupedVehiclesList(
                            context,
                            provider,
                            isDarkTheme,
                          );
                        }

                        return RefreshIndicator(
                          color: AllDesigns.appColor,
                          onRefresh: provider.refreshVehicles,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(0, 14, 0, 88),
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemCount: provider.filteredVehicles.length,
                            itemBuilder: (context, index) {
                              final records = provider.filteredVehicles[index];
                              return _buildVehicleItem(
                                context,
                                records,
                                isDarkTheme,
                              );
                            },
                          ),
                        );
                      },
                    ),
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

              /// Hidden while any of the list's shimmer states are showing
              /// (initial load, clearing filters, applying filters) so it
              /// doesn't float over the skeleton — it reappears once the
              /// real list (data or the empty state) is on screen.
              final bool isShimmering =
                  provider.isLoading ||
                  provider.isClearingAllFields ||
                  provider.isFilterApplying;
              if (isShimmering) {
                return const SizedBox.shrink();
              }
              return _buildSpeedDial(context);
            },
          ),
        );
      },
    );
  }

  Widget paginationControls(VehiclesProvider provider, bool isDarkTheme) {
    if (provider.totalCount == 0) return const SizedBox();

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        PaginationControls(
          showArrows: provider.totalCount > provider.pageSize,
          isDark: isDarkTheme,
          paginationText:
              '${provider.startIndex}-${provider.endIndex}/${provider.totalCount}',
          canGoToPreviousPage: provider.canGoPrevious,
          onPreviousPage: provider.previousPage,
          canGoToNextPage: provider.canGoNext,
          onNextPage: provider.nextPage,
        ),
      ],
    );
  }

  Widget _buildVehicleItem(
    BuildContext context,
    FleetVehicle records,
    bool isDarkTheme,
  ) {
    /// Odoo's image field returns `false` (not simply absent) when unset,
    /// and a stale/truncated sync can leave a few garbage bytes behind
    /// either way — both read as "non-null" to a bare check, but neither
    /// decodes as an image, which throws an uncaught "Invalid image data"
    /// exception on every frame if handed straight to `Image.memory`.
    final safeVehicleImage = safeImageBytes(records.imageBytes);

    /// §8 — canonical flat card via the shared MoboCard widget.
    return MoboCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(12),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VehiclesDetailsPage(
              imageBytes: records.imageBytes,
              vehicleId: records.id,
            ),
          ),
        );
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipOval(
            child: safeVehicleImage != null
                ? Image.memory(
                    safeVehicleImage,
                    width: 50,
                    height: 50,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      width: 50,
                      height: 50,
                      alignment: Alignment.center,
                      color: isDarkTheme
                          ? AllDesigns.greyShade800Color
                          : Colors.white,
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedCar05,
                        size: 24,
                        color: isDarkTheme
                            ? AllDesigns.whiteColor
                            : Colors.black,
                      ),
                    ),
                  )
                : Container(
                    width: 50,
                    height: 50,
                    alignment: Alignment.center,
                    color: isDarkTheme
                        ? AllDesigns.greyShade800Color
                        : Colors.white,
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedCar05,
                      size: 24,
                      color: isDarkTheme ? AllDesigns.whiteColor : Colors.black,
                    ),
                  ),
          ),

          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                buildText(
                  text: records.licensePlate,
                  fontSize: 14,
                  color: AllDesigns.appColor,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ),
                const SizedBox(height: 6),
                buildText(
                  text: records.model,
                  fontSize: 14,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade600Color,
                  fontWeight: FontWeight.normal,
                  letterSpacing: 0,
                ),
                const SizedBox(height: 4),
                buildText(
                  text: records.driver,
                  fontSize: 14,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.greyShade600Color,
                  fontWeight: FontWeight.normal,
                  letterSpacing: 0,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// §8 — grouped rendering for [VehiclesProvider.groupedVehicles] — one
  /// collapsible [AppGroupExpansionTile] per group, each holding the same
  /// [_buildVehicleItem] cards the flat list uses.
  Widget _buildGroupedVehiclesList(
    BuildContext context,
    VehiclesProvider provider,
    bool isDarkTheme,
  ) {
    final grouped = provider.groupedVehicles;
    final sortedKeys = grouped.keys.toList();
    final allExpanded = sortedKeys.every((key) => _expandedGroups[key] ?? true);
    final anyExpanded = sortedKeys.any((key) => _expandedGroups[key] ?? true);

    return RefreshIndicator(
      color: AllDesigns.appColor,
      onRefresh: provider.refreshVehicles,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(0, 14, 0, 88),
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
            final vehiclesInGroup = grouped[key]!;
            final isExpanded = _expandedGroups[key] ?? true;
            return AppGroupExpansionTile(
              label: key,
              count: vehiclesInGroup.length,
              itemLabel: 'vehicle',
              isDark: isDarkTheme,
              isExpanded: isExpanded,
              icon: HugeIcons.strokeRoundedCar05,
              onToggle: () {
                setState(() => _expandedGroups[key] = !isExpanded);
              },
              children: vehiclesInGroup
                  .map(
                    (records) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildVehicleItem(context, records, isDarkTheme),
                    ),
                  )
                  .toList(),
            );
          }),
        ],
      ),
    );
  }

  Widget _vehicleFilterPaginationWidget({
    required VehiclesProvider provider,
    required bool isDarkTheme,
  }) {
    /// Keep this row hidden until the first load fully settles (data +
    /// isLoading flip together). Otherwise `totalCount` lands one frame
    /// before `isLoading` turns false, and this row briefly pops in with
    /// real content while the list below is still showing its shimmer.
    final bool isInitialLoading = provider.isLoading && !provider.hasLoadedOnce;
    if (isInitialLoading) return const SizedBox();

    final bool hasFilters = provider.selectedFilters.isNotEmpty;
    final bool hasData = provider.totalCount > 0;
    final bool hasGroupBy = provider.groupBy != VehicleGroupBy.none;

    /// Hide only when nothing is active and there's no data either.
    if (!hasFilters && !hasGroupBy && !hasData) return const SizedBox();

    return Row(
      children: [
        /// Filter count (ALWAYS show if filters applied)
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
              if (hasGroupBy)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedLayer,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 70),
                        child: Text(
                          provider.groupBy.label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          )
        else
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
        if (provider.totalCount > 0) ...[
          PaginationControls(
            showArrows: provider.totalCount > provider.pageSize,
            isDark: isDarkTheme,
            paginationText:
                '${provider.startIndex}-${provider.endIndex}/${provider.totalCount}',
            canGoToPreviousPage: provider.canGoPrevious,
            onPreviousPage: provider.previousPage,
            canGoToNextPage: provider.canGoNext,
            onNextPage: provider.nextPage,
          ),
        ],
      ],
    );
  }

  Widget paginationWidget(
    BuildContext context,
    VehiclesProvider provider,
    bool isDarkTheme,
  ) {
    if (provider.totalCount == 0) return const SizedBox();
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ActiveFiltersBadge(count: provider.activeFiltersCount),

        const Spacer(),
        PaginationControls(
          showArrows: provider.totalCount > provider.pageSize,
          isDark: isDarkTheme,
          paginationText:
              '${provider.startIndex}-${provider.endIndex}/${provider.totalCount}',
          canGoToPreviousPage: provider.canGoPrevious,
          onPreviousPage: provider.previousPage,
          canGoToNextPage: provider.canGoNext,
          onNextPage: provider.nextPage,
        ),
      ],
    );
  }

  Widget vehicleShimmerItem(BuildContext context, bool isDarkTheme) {
    final size = MediaQuery.of(context).size;

    final baseColor = isDarkTheme
        ? AllDesigns.greyShade700Color
        : Colors.grey.shade300;
    final highlightColor = isDarkTheme
        ? Colors.grey.shade600
        : Colors.grey.shade100;

    /// Same card shell as the real `_buildVehicleItem` (radius, border,
    /// shadow, padding) so loading and loaded states don't visually jump —
    /// only the bone shapes inside shimmer, not the card itself, which
    /// otherwise erases the contrast between the card's own background and
    /// the placeholder shapes (both ending up the same flat white leaves one
    /// undifferentiated block instead of a recognizable avatar + text-line
    /// skeleton).
    return MoboCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(12),
      child: Shimmer.fromColors(
        baseColor: baseColor,
        highlightColor: highlightColor,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
              ),
            ),

            const SizedBox(width: 12),

            /// Text shimmer lines
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 16,
                    width: size.width * 0.45,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 14,
                    width: size.width * 0.35,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 14,
                    width: size.width * 0.25,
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
  }

  void buildBottomSheet({
    required BuildContext context,
    required VehiclesProvider provider,
    required Color mainWidgetColor,
    required bool isDarkTheme,
  }) {
    showAdaptiveSheet<void>(
      context: context,
      dismissible: false,
      builder: (isDialog) => VehiclesFilterBottomSheet(
        isDarkTheme: isDarkTheme,
        isDialog: isDialog,
      ),
    );
  }

  Widget buildContainerWidget({
    required void Function()? onTap,
    required String? buttonName,
    required Color buttonTextColor,
    required Color? containerColor,
    required Color borderColors,
    double? width,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: width,
        constraints: const BoxConstraints(minHeight: 44, minWidth: 140),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
        decoration: BoxDecoration(
          color: containerColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColors, width: 1.5),
        ),
        child: Center(
          child: buildText(
            text: buttonName,
            fontSize: 15,
            color: buttonTextColor,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }

  Widget buildText({
    required String? text,
    required double? fontSize,
    required Color color,
    required FontWeight fontWeight,
    required double? letterSpacing,
    int maxLines = 2,
    TextOverflow overflow = TextOverflow.ellipsis,
  }) {
    return Text(
      text ?? "",
      maxLines: maxLines,
      softWrap: true,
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
  }) {
    return HugeIcon(icon: icon, color: color, size: size);
  }

  /// A single create action, so [MoboFab] renders a plain floating button
  /// (not a speed dial).
  Widget _buildSpeedDial(BuildContext context) {
    return MoboFab(
      actions: [
        MoboFabAction(
          icon: HugeIcons.strokeRoundedCar05,
          label: 'Create Vehicle',
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => EditVehiclesDetailsPage(vehicleId: 0),
              ),
            );
          },
        ),
      ],
    );
  }
}
