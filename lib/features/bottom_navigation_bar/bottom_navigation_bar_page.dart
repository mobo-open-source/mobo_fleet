import 'package:flutter/material.dart';
import 'package:mobo_projects/core/services/database_expiry_service.dart';
import 'package:flutter_snake_navigationbar/flutter_snake_navigationbar.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/features/activity/activity_page.dart';
import 'package:mobo_projects/features/bottom_navigation_bar/bottom_navigation_bar_provider.dart';
import 'package:mobo_projects/features/dashboard/dashboard_page.dart';
import 'package:mobo_projects/features/drivers/drivers_page.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/features/vehicles/vehicles_page.dart';
import 'package:mobo_projects/core/routing/page_transition.dart';
import 'package:mobo_projects/features/company/providers/company_provider.dart';
import 'package:mobo_projects/features/company/widgets/company_selector_widget.dart';
import 'package:mobo_projects/features/profile/pages/profile_screen.dart';
import 'package:mobo_projects/features/profile/providers/profile_provider.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import '../../shared/services/review_service.dart';
import '../../shared/widgets/navigation/app_navigation_rail.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../shared/widgets/dialogs/common_dialog.dart';
import '../../core/providers/logout_view_model.dart';
import '../admin_permissioncheck/fleet_permission_provider.dart';

class BottomNavigationBarPage extends StatefulWidget {
  final int initialIndex;
  final int? activityTabIndex;
  final int? vehicleId;
  final bool isTest;

  const BottomNavigationBarPage({
    super.key,
    this.initialIndex = 0,
    this.vehicleId,
    this.activityTabIndex,
    this.isTest = false,
  });

  @override
  State<BottomNavigationBarPage> createState() =>
      _BottomNavigationBarPageState();
}

class _BottomNavigationBarPageState extends State<BottomNavigationBarPage>
    with WidgetsBindingObserver {
  static const List<String> appBarTitles = [
    'Dashboard',
    'Vehicles',
    'Drivers',
    'Activity',
  ];

  @override
  void initState() {
    super.initState();

    /// The selected tab lives in [BottomNavigationBarProvider] rather than in
    /// this State, so descendants (the dashboard tiles) can switch tabs
    /// without pushing another shell. Seeded silently — nothing is listening
    /// yet, and notifying during initState would fire mid-build.
    context.read<BottomNavigationBarProvider>().seedTab(
      widget.initialIndex,
      activityTabIndex: widget.activityTabIndex,
      vehicleId: widget.vehicleId,
    );
    if (widget.isTest) return;

    WidgetsBinding.instance.addObserver(this);

    /// Offer the rating prompt from the home shell, so it isn't gated behind
    /// the Fleet permission check or the dashboard's data fetches. Mirrors the
    /// event app's HomeScaffold.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ReviewService().checkAndShowRating(context);
      await ReviewService().printReviewStats();
    });

    /// This shell only ever mounts fresh once per login/app launch — a
    /// resumed app brings this same widget straight back to the foreground
    /// without rebuilding it, so [didChangeAppLifecycleState] below is what
    /// covers "reopening the app" from the background.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshAppBarData();
      _enforceFleetAccess();
    });
  }

  bool _accessDenialHandled = false;

  /// A user with neither Fleet group has nothing to do in this app, so rather
  /// than leaving them on screens that each say "Access Denied", explain it
  /// once in a pop-up and log them out. Only acts on a confirmed denial — a
  /// failed check (offline, server hiccup) never logs anyone out.
  Future<void> _enforceFleetAccess() async {
    final perm = context.read<FleetPermissionProvider>();
    await perm.ensureResolved();
    if (!mounted || _accessDenialHandled || !perm.isAccessDenied) return;
    _accessDenialHandled = true;

    await CommonDialog.alert(
      context,
      title: 'Access Denied',
      message:
          'Your account does not have access to the Fleet app. Please contact '
          'your administrator for permission. You will now be logged out.',
      confirmText: 'OK',
      icon: HugeIcons.strokeRoundedAlertCircle,
    );
    if (!mounted) return;
    await context.read<LogoutViewModel>().logoutNow(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _enforceDatabaseExpiry();
      _refreshAppBarData();
    }
  }

  /// Database-expiry backstop on every foreground resume: Odoo only refuses
  /// NEW logins once a database is truly expired, so a user already inside
  /// the app would otherwise keep working until their next login. Shown
  /// inline on Server Setup (like every other error there), not a snackbar.
  Future<void> _enforceDatabaseExpiry() async {
    if (!await DatabaseExpiryService.enforceOnActiveSession()) return;
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(
      '/server_setup',
      (route) => false,
      arguments: {'initialErrorMessage': DatabaseExpiredException.message},
    );
  }

  /// Refetches the AppBar's company list and user profile — the two pieces
  /// of state that can go stale while the app sits in the background (the
  /// user's company/profile changed server-side, or from another device)
  /// but that nothing else routinely re-fetches once this shell is already
  /// mounted.
  void _refreshAppBarData() {
    context.read<CompanyProvider>().initialize();
    context.read<ProfileProvider>().fetchUserProfile(forceRefresh: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  List<Widget> screensFor(BottomNavigationBarProvider nav) => [
    DashboardPage(),
    VehiclesPage(),
    DriversPage(),
    ActivityPage(
      /// Keyed so switching to Activity with a different sub-tab or vehicle
      /// rebuilds it, instead of reusing the state of the previous visit.
      key: ValueKey(
        'activity-${nav.activityTabIndex}-${nav.vehicleId}-${nav.activityNonce}',
      ),
      vehicleId: nav.vehicleId,
      activityTabIndex: nav.activityTabIndex,
      presetFilter: nav.activityFilter,
    ),
  ];

  /// §13 — one tab: icon in a 5px vertical pad, active icon recoloured to
  /// primary (light) / white (dark).
  BottomNavigationBarItem _navItem(
    List<List<dynamic>> icon,
    String label,
    bool isDarkTheme,
  ) {
    return BottomNavigationBarItem(
      icon: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: HugeIcon(icon: icon, size: 25),
      ),
      activeIcon: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: HugeIcon(
          icon: icon,
          size: 25,
          color: isDarkTheme ? AllDesigns.whiteColor : AllDesigns.appColor,
        ),
      ),
      label: label,
    );
  }

  /// Shared by the portrait snake bar and the landscape rail so the two can
  /// never drift apart on which tabs exist or their order.
  static const List<NavRailItem> _railItems = [
    (icon: HugeIcons.strokeRoundedDashboardSquare02, label: 'Dashboard'),
    (icon: HugeIcons.strokeRoundedShippingTruck02, label: 'Vehicles'),
    (icon: HugeIcons.strokeRoundedUserMultiple03, label: 'Drivers'),
    (icon: HugeIcons.strokeRoundedCalendar03, label: 'Activity'),
  ];

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final scaffold = Theme.of(context).scaffoldBackgroundColor;
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final nav = context.watch<BottomNavigationBarProvider>();
    final int currentIndex = nav.index;

    /// Tabs are provider state, not routes, so the system back gesture has
    /// nothing to pop and would close the app from Vehicles/Drivers/Activity.
    /// Intercept it there and return to the Dashboard first; only from the
    /// Dashboard itself does back leave the app.
    return PopScope(
      canPop: currentIndex == FleetTabs.dashboard,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) nav.openTab(FleetTabs.dashboard);
      },
      child: Scaffold(
        appBar: AppBar(
          surfaceTintColor: Colors.transparent,
          backgroundColor: scaffold,
          automaticallyImplyLeading: false,
          elevation: 0,
          title: Text(
            appBarTitles[currentIndex],
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w600,
              color: isDarkTheme
                  ? AllDesigns.whiteColor
                  : AllDesigns.blackColor,
              letterSpacing: 0,
            ),
          ),
          actions: _buildProfileActions(context),
        ),

        /// Landscape moves the tab bar to a left-hand rail — rotating gives up
        /// height but gains width a bottom strip can't use. Portrait is
        /// untouched.
        body: isLandscape
            ? Row(
                children: [
                  AppNavigationRail(
                    items: _railItems,
                    currentIndex: currentIndex,
                    onTabSelected: nav.openTab,
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: isDarkTheme
                        ? AllDesigns.greyShade800Color
                        : AllDesigns.greyShade300Color,
                  ),
                  Expanded(child: screensFor(nav)[currentIndex]),
                ],
              )
            : screensFor(nav)[currentIndex],

        /// §13 — fixed height 70 and elevation 8: the one navigation element the
        /// style guide allows a real shadow.
        bottomNavigationBar: isLandscape
            ? null
            : SnakeNavigationBar.color(
                behaviour: SnakeBarBehaviour.pinned,
                snakeShape: SnakeShape.indicator,
                padding: EdgeInsets.zero,
                height: 70,
                elevation: 8,
                backgroundColor: isDarkTheme
                    ? AllDesigns.greyShade900Color
                    : AllDesigns.whiteColor,
                shadowColor: isDarkTheme
                    ? AllDesigns.black26
                    : AllDesigns.greyShade300Color,
                unselectedItemColor: isDarkTheme
                    ? AllDesigns.greyShade400Color
                    : AllDesigns.blackColor,
                selectedItemColor: isDarkTheme
                    ? AllDesigns.whiteColor
                    : AllDesigns.appColor,
                snakeViewColor: AllDesigns.appColor,
                showSelectedLabels: true,
                showUnselectedLabels: true,
                currentIndex: currentIndex,
                onTap: nav.openTab,

                /// §13 — the selected label is one step larger and bolder.
                selectedLabelStyle: GoogleFonts.manrope(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDarkTheme
                      ? AllDesigns.whiteColor
                      : AllDesigns.appColor,
                ),
                unselectedLabelStyle: GoogleFonts.manrope(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isDarkTheme
                      ? AllDesigns.greyShade400Color
                      : AllDesigns.greyShade600Color,
                ),

                /// §13 — each icon sits in a 5px vertical pad, with the active icon
                /// recoloured to primary (light) / white (dark).
                items: [
                  _navItem(
                    HugeIcons.strokeRoundedDashboardSquare02,
                    'Dashboard',
                    isDarkTheme,
                  ),
                  _navItem(
                    HugeIcons.strokeRoundedShippingTruck02,
                    'Vehicles',
                    isDarkTheme,
                  ),
                  _navItem(
                    HugeIcons.strokeRoundedUserMultiple03,
                    'Drivers',
                    isDarkTheme,
                  ),
                  _navItem(
                    HugeIcons.strokeRoundedCalendar03,
                    'Activity',
                    isDarkTheme,
                  ),
                ],
              ),
      ),
    );
  }

  List<Widget> _buildProfileActions(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return [
      CompanySelectorWidget(
        onCompanyChanged: () async {
          if (!mounted) return;
          final provider = context.read<CompanyProvider>();
          final companyName =
              provider.selectedCompany?['name']?.toString() ?? 'company';
          await context.read<ProfileProvider>().fetchUserProfile(
            forceRefresh: true,
          );
          await context.read<BottomNavigationBarProvider>().refreshAll(context);
          CustomSnackbar.showSuccess(context, 'Switched to $companyName');
        },
      ),
      Container(
        margin: const EdgeInsets.only(right: 8),
        child: Consumer<ProfileProvider>(
          builder: (context, profileProvider, child) {
            final userAvatar = profileProvider.userAvatar;
            final isLoading = profileProvider.isLoading && userAvatar == null;

            return IconButton(
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: isLoading
                    ? SizedBox(
                        key: const ValueKey('avatar_loading'),
                        width: 32,
                        height: 32,
                        child: Shimmer.fromColors(
                          baseColor: isDark
                              ? Colors.grey[700]!
                              : Colors.grey[300]!,
                          highlightColor: isDark
                              ? Colors.grey[600]!
                              : Colors.grey[200]!,
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDark ? Colors.grey[800] : Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      )
                    : CircleAvatar(
                        key: ValueKey(
                          userAvatar != null
                              ? 'avatar_with_image'
                              : 'avatar_placeholder',
                        ),
                        radius: 16,
                        backgroundColor: isDark
                            ? Colors.grey[800]
                            : Colors.grey[300],
                        child: userAvatar != null
                            ? ClipOval(
                                child: Image.memory(
                                  userAvatar,
                                  width: 32,
                                  height: 32,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) {
                                    return HugeIcon(
                                      icon: HugeIcons.strokeRoundedUserCircle,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54,
                                      size: 18,
                                    );
                                  },
                                ),
                              )
                            : CircleAvatar(
                                key: const ValueKey('avatar_placeholder'),
                                radius: 16,
                                backgroundColor: isDark
                                    ? Colors.grey[800]
                                    : Colors.grey[300],
                                child: ClipOval(
                                  child: HugeIcon(
                                    icon: HugeIcons.strokeRoundedUserCircle,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black54,
                                    size: 18,
                                  ),
                                ),
                              ),
                      ),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  dynamicRoute(context, const ProfileScreen()),
                ).then((_) {
                  if (mounted) {
                    context.read<ProfileProvider>().fetchUserProfile(
                      forceRefresh: true,
                    );
                  }
                });
              },
            );
          },
        ),
      ),
    ];
  }
}
