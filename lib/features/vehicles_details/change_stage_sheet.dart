import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/core/designs/custom_designs.dart';
import 'package:mobo_projects/core/theme/app_theme.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_state.dart';
import 'package:mobo_projects/shared/widgets/sheets/adaptive_sheet.dart';
import 'package:mobo_projects/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

/// Picker for a vehicle's Kanban stage (`fleet.vehicle.state`) — the mobile
/// stand-in for dragging a card between Odoo's Kanban columns. A single pick
/// that writes immediately, so there is no Apply step.
///
/// A bottom sheet in portrait and a centred dialog in landscape (see
/// [showAdaptiveSheet]).
class ChangeStageSheet extends StatefulWidget {
  final int vehicleId;
  final int? currentStateId;
  final bool isDialog;

  const ChangeStageSheet({
    super.key,
    required this.vehicleId,
    required this.currentStateId,
    this.isDialog = false,
  });

  /// Loads the stages and shows the picker.
  static Future<void> show(
    BuildContext context, {
    required int vehicleId,
    required int? currentStateId,
  }) {
    context.read<VehiclesDetailsProvider>().fetchVehicleStates();
    return showAdaptiveSheet<void>(
      context: context,
      builder: (isDialog) => ChangeStageSheet(
        vehicleId: vehicleId,
        currentStateId: currentStateId,
        isDialog: isDialog,
      ),
    );
  }

  @override
  State<ChangeStageSheet> createState() => _ChangeStageSheetState();
}

class _ChangeStageSheetState extends State<ChangeStageSheet> {
  /// The stage being written right now — gets the row spinner.
  int? _updatingId;

  Future<void> _select(
    VehiclesDetailsProvider provider,
    VehicleStateItem stage,
  ) async {
    final navigator = Navigator.of(context);
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    setState(() => _updatingId = stage.id);
    final ok = await provider.updateVehicleState(
      vehicleId: widget.vehicleId,
      newState: stage,
    );

    /// Closed by the user meanwhile: a pop would close the page behind it.
    if (mounted) navigator.pop();
    if (!rootContext.mounted) return;
    if (ok) {
      CustomSnackbar.showSuccess(rootContext, 'Moved to ${stage.name}');
    } else {
      CustomSnackbar.showFailure(
        rootContext,
        title: "Couldn't update the stage",
        message:
            provider.stageError ?? 'Something went wrong. Please try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenHeight = MediaQuery.sizeOf(context).height;

    return Container(
      constraints: BoxConstraints(
        maxHeight: widget.isDialog ? screenHeight - 48 : screenHeight * 0.7,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.grey[50],
        borderRadius: widget.isDialog
            ? BorderRadius.circular(AppRadius.lg)
            : const BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.isDialog)
              const SizedBox(height: 8)
            else
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey[700] : Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            _header(isDark),
            Divider(
              height: 1,
              thickness: 1,
              color: isDark ? Colors.grey[800] : Colors.grey[200],
            ),
            Flexible(
              child: Consumer<VehiclesDetailsProvider>(
                builder: (_, provider, __) => _body(provider, isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Change Stage',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? AllDesigns.whiteColor : AllDesigns.blackColor,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.pop(context),
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedCancel01,
              size: 22,
              color: isDark
                  ? AllDesigns.whiteColor
                  : AllDesigns.greyShade700Color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(VehiclesDetailsProvider provider, bool isDark) {
    if (provider.isVehicleStateLoading) return _skeleton(isDark);

    if (provider.vehicleStateError) {
      return _message(
        isDark,
        icon: HugeIcons.strokeRoundedAlertCircle,
        color: StatusColors.red,
        text: "Couldn't load stages",
        action: OutlinedButton(
          onPressed: provider.fetchVehicleStates,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.primaryColor,
            side: const BorderSide(color: AppTheme.primaryColor, width: 1.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
          child: const Text('Retry'),
        ),
      );
    }

    final states = provider.modelVehicleState?.records ?? [];
    if (states.isEmpty) {
      return _message(
        isDark,
        icon: HugeIcons.strokeRoundedLayers01,
        color: Colors.grey,
        text: 'No stages available',
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      itemCount: states.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (_, i) {
        final stage = states[i];
        return _StageTile(
          name: stage.name,
          isSelected: stage.id == widget.currentStateId,
          isUpdating: _updatingId == stage.id,
          // Nothing else is tappable while a write is in flight.
          enabled: _updatingId == null && !provider.isVehicleStateUpdating,
          isDark: isDark,
          onTap: () => _select(provider, stage),
        );
      },
    );
  }

  /// Skeleton rows in the shape of the real tiles, rather than a spinner.
  Widget _skeleton(bool isDark) {
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.grey[800]! : Colors.grey[200]!,
      highlightColor: isDark ? Colors.grey[700]! : Colors.grey[50]!,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 5; i++)
              Container(
                height: 48,
                margin: const EdgeInsets.only(bottom: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _message(
    bool isDark, {
    required List<List<dynamic>> icon,
    required Color color,
    required String text,
    Widget? action,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HugeIcon(icon: icon, size: 32, color: color),
          const SizedBox(height: 12),
          Text(
            text,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 16), action],
        ],
      ),
    );
  }
}

/// One selectable stage: a 12px-rounded row, primary-tinted with a tick when
/// it is the current stage.
class _StageTile extends StatelessWidget {
  final String name;
  final bool isSelected;
  final bool isUpdating;
  final bool enabled;
  final bool isDark;
  final VoidCallback onTap;

  const _StageTile({
    required this.name,
    required this.isSelected,
    required this.isUpdating,
    required this.enabled,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const primary = AppTheme.primaryColor;
    final canTap = enabled && !isSelected;

    return Material(
      color: isSelected ? primary.withValues(alpha: 0.1) : Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: canTap ? onTap : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    color: isSelected
                        ? primary
                        : (isDark ? Colors.white : Colors.black87),
                  ),
                ),
              ),
              if (isUpdating)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: primary,
                  ),
                )
              else if (isSelected)
                HugeIcon(
                  icon: HugeIcons.strokeRoundedTick02,
                  size: 20,
                  color: primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
