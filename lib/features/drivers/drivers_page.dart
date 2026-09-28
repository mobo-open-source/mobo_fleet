import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_view.dart';
import 'package:mobo_projects/features/drivers/add_driver_page.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import 'drivers_page_provider.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_field.dart';
import 'package:mobo_projects/shared/widgets/pagination/pagination_controls.dart';

class DriversPage extends StatefulWidget {
  final bool skipPermissionGate;
  const DriversPage({super.key, this.skipPermissionGate = false});

  @override
  State<DriversPage> createState() => _DriversPageState();
}

class _DriversPageState extends State<DriversPage> {
  Future<void> _onRefresh() async {
    final provider = context.read<DriversPageProvider>();
    await provider.fetchDrivers();
    provider.driverSearchFilterController.clear();
    provider.resetPagination();
    provider.updateDriverSearch("");
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final perm = context.read<FleetPermissionProvider>();
      if (!perm.canAccessFleet) return;
      context.read<DriversPageProvider>().fetchDrivers();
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
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                MoboSearchField(
                  controller: provider.driverSearchFilterController,
                  hintText: "Search drivers...",
                  onChanged: provider.updateDriverSearch,
                  onClear: () => provider.updateDriverSearch(""),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: () {
                    if (provider.isInitialLoad) {
                      return _driversShimmerList(isDarkTheme: isDarkTheme);
                    }

                    if (provider.isLoading &&
                        provider.modelDriverLists == null) {
                      return _driversShimmerList(isDarkTheme: isDarkTheme);
                    }

                    if (provider.modelDriverLists == null ||
                        provider.modelDriverLists!.records.isEmpty) {
                      return Center(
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
                            buildText(
                              text: "No DriversPage Available",
                              fontSize: 18,
                              color: isDarkTheme
                                  ? AllDesigns.white
                                  : AllDesigns.blackColor,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0,
                            ),
                          ],
                        ),
                      );
                    }

                    return RefreshIndicator(
                      onRefresh: _onRefresh,
                      child: Column(
                        children: [
                          const SizedBox(height: 10),
                          paginationWidget(context, provider, isDarkTheme),
                          const SizedBox(height: 10),
                          Expanded(
                            child: _driverWidgetList(
                              provider: provider,
                              isDarkTheme: isDarkTheme,
                            ),
                          ),
                        ],
                      ),
                    );
                  }(),
                ),
              ],
            ),
          ),
          floatingActionButton: Consumer<FleetPermissionProvider>(
            builder: (context, perm, _) {
              if (!perm.isFleetAdmin) {
                return const SizedBox.shrink();
              }
              return FloatingActionButton(
                backgroundColor: AllDesigns.appColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddDriverPage()),
                  );
                },
                child: const Icon(Icons.add),
              );
            },
          ),
        );
      },
    );
  }

  /// Widget Pagination
  Widget paginationWidget(
    BuildContext context,
    DriversPageProvider provider,
    bool isDarkTheme,
  ) {
    if (provider.totalCount == 0) return const SizedBox();
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        PaginationControls(
          isDark: isDarkTheme,
          paginationText:
              '${provider.startIndex}-${provider.endIndex}/${provider.totalCount}',
          canGoToPreviousPage: provider.canGoPrevious && !provider.isPageChanging,
          onPreviousPage: provider.previousPage,
          canGoToNextPage: provider.canGoNext && !provider.isPageChanging,
          onNextPage: provider.nextPage,
        ),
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
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 88),
      itemCount: 8,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return Shimmer.fromColors(
          baseColor: isDarkTheme
              ? AllDesigns.greyShade800Color
              : Colors.grey.shade300,
          highlightColor: isDarkTheme
              ? AllDesigns.greyShade700Color
              : Colors.grey.shade100,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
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
                        height: 14,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 12,
                        width: MediaQuery.of(context).size.width * 0.5,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 12,
                        width: MediaQuery.of(context).size.width * 0.35,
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
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 88),
      itemCount: drivers.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final driver = drivers[index];

        final Uint8List? driverImage = provider.decodeBase64Image(
          driver?.avatar128,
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

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: () {
        Navigator.pushNamed(
          context,
          '/driverDetails',
          arguments: {
            'name': driver?.completeName ?? "",
            'phone': driver?.phone ?? "",
            'id': driver?.id ?? 0,
            'photo': driver?.avatar128,
          },
        );
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDarkTheme
              ? AllDesigns.greyShade800Color
              : AllDesigns.whiteColor,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: AppTheme.cardBorder(isDarkTheme),
            width: 0.5,
          ),
          boxShadow: AppShadows.card,
        ),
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
                      errorBuilder: (_, __, ___) =>
                          _driverInitials(name: name),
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
                  if (driver?.city?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 4),
                    Text(
                      driver.city,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: metaColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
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
