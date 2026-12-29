import 'package:flutter/material.dart';
import 'package:mobo_projects/features/admin_permissioncheck/widget_admin_permission.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:provider/provider.dart';

/// Shows [child] only to users who may open the Fleet app.
class FleetPermissionView extends StatelessWidget {
  final Widget child;
  final String pageName;

  /// Shown in place of the bare spinner while the permission check is in
  /// flight — pass the page's own shimmer skeleton so a cold app start
  /// reads as "shimmer, then data or empty state" instead of flashing an
  /// unstyled loading screen before the shimmer ever appears.
  final Widget? loadingWidget;
  const FleetPermissionView({
    super.key,
    required this.child,
    required this.pageName,
    this.loadingWidget,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<FleetPermissionProvider>(
      builder: (context, perm, _) {
        if (!perm.hasChecked || perm.isLoading) {
          return loadingWidget ??
              const Center(child: CircularProgressIndicator());
        }

        if (!perm.canAccessFleet) {
          return WidgetAdminPermission(pageName: pageName);
        }

        return child;
      },
    );
  }
}
