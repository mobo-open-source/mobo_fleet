import 'package:flutter/material.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/theme/app_theme.dart';

/// One create-style action offered by [MoboFab].
class MoboFabAction {
  final List<List<dynamic>> icon;
  final String label;
  final VoidCallback onTap;

  const MoboFabAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });
}

/// The app's floating action button.
///
/// A single action renders as a plain floating button carrying that action's
/// own icon (and the label as its tooltip) — tapping it goes straight there.
/// A speed dial only makes sense with two or more actions, so that is the
/// only case that gets one.
class MoboFab extends StatelessWidget {
  final List<MoboFabAction> actions;
  final bool isDark;

  const MoboFab({super.key, required this.actions, this.isDark = false});

  static const double _iconSize = 24;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();

    if (actions.length == 1) {
      final action = actions.first;
      return FloatingActionButton(
        heroTag: null,
        tooltip: action.label,
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        onPressed: action.onTap,
        child: HugeIcon(
          icon: action.icon,
          color: Colors.white,
          size: _iconSize,
        ),
      );
    }

    return SpeedDial(
      icon: Icons.add,
      activeIcon: Icons.close,
      backgroundColor: AppTheme.primaryColor,
      foregroundColor: Colors.white,
      overlayColor: Colors.black,
      overlayOpacity: 0.3,
      spacing: 12,
      spaceBetweenChildren: 12,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      children: [
        for (final action in actions)
          SpeedDialChild(
            child: HugeIcon(
              icon: action.icon,
              color: Colors.white,
              size: _iconSize,
            ),
            backgroundColor: AppTheme.primaryColor,
            label: action.label,
            labelStyle: TextStyle(color: isDark ? Colors.white : Colors.black),
            onTap: action.onTap,
          ),
      ],
    );
  }
}
