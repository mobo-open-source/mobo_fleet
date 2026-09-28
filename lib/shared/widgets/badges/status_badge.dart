import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Status badge (CLAUDE.md §10).
///
/// Canonical formula: no border, radius 18, 11px/w600 text with
/// `letterSpacing: 0.1`, tinted from the [StatusColors] semantic map. Use this
/// for order/quotation/transfer/service state — never for categorisation, which
/// is what [TagChip] is for.
class StatusBadge extends StatelessWidget {
  /// The raw state key (e.g. `draft`, `cancel`). Used for both the colour
  /// lookup and the fallback label.
  final String status;

  /// Overrides the label and/or colour derived from [status].
  final StatusBadgeStyle? style;

  const StatusBadge({super.key, required this.status, this.style});

  /// Transfer states.
  factory StatusBadge.transfer(String state) =>
      StatusBadge(status: state, style: _transferStyle(state));

  /// Order states.
  factory StatusBadge.order(String state) =>
      StatusBadge(status: state, style: _orderStyle(state));

  /// Invoice states.
  factory StatusBadge.invoice(String state) =>
      StatusBadge(status: state, style: _invoiceStyle(state));

  /// Fleet vehicle / service states.
  factory StatusBadge.fleet(String state) => StatusBadge(status: state);

  static StatusBadgeStyle _transferStyle(String state) {
    switch (state.toLowerCase()) {
      case 'draft':
        return const StatusBadgeStyle(
          label: 'Draft',
          color: StatusColors.orange,
        );
      case 'waiting':
      case 'confirmed':

        /// Odoo surfaces the `confirmed` state as "Waiting".
        return const StatusBadgeStyle(
          label: 'Waiting',
          color: StatusColors.orange,
        );
      case 'assigned':
        return const StatusBadgeStyle(
          label: 'Ready',
          color: StatusColors.blue,
        );
      case 'done':
        return const StatusBadgeStyle(
          label: 'Done',
          color: StatusColors.green,
        );
      case 'cancel':
      case 'cancelled':
        return const StatusBadgeStyle(
          label: 'Cancelled',
          color: StatusColors.red,
        );
      default:
        return StatusBadgeStyle(
          label: StatusColors.labelFor(state),
          color: StatusColors.grey,
        );
    }
  }

  static StatusBadgeStyle _orderStyle(String state) {
    switch (state.toLowerCase()) {
      case 'draft':
        return const StatusBadgeStyle(
          label: 'Draft',
          color: StatusColors.orange,
        );
      case 'sent':
        return const StatusBadgeStyle(
          label: 'Sent',
          color: StatusColors.blue,
        );
      case 'sale':
        return const StatusBadgeStyle(
          label: 'Sale Order',
          color: StatusColors.green,
        );
      case 'done':
        return const StatusBadgeStyle(
          label: 'Done',
          color: StatusColors.green,
        );
      case 'cancel':
        return const StatusBadgeStyle(
          label: 'Cancelled',
          color: StatusColors.red,
        );
      default:
        return StatusBadgeStyle(
          label: StatusColors.labelFor(state),
          color: StatusColors.grey,
        );
    }
  }

  static StatusBadgeStyle _invoiceStyle(String state) {
    switch (state.toLowerCase()) {
      case 'draft':
        return const StatusBadgeStyle(
          label: 'Draft',
          color: StatusColors.orange,
        );
      case 'posted':
        return const StatusBadgeStyle(
          label: 'Posted',
          color: StatusColors.green,
        );
      case 'paid':
        return const StatusBadgeStyle(
          label: 'Paid',
          color: StatusColors.green,
        );
      case 'cancel':
        return const StatusBadgeStyle(
          label: 'Cancelled',
          color: StatusColors.red,
        );
      default:
        return StatusBadgeStyle(
          label: StatusColors.labelFor(state),
          color: StatusColors.grey,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return StatusColors.buildStatusBadge(
      status,
      isDark: isDark,
      label: style?.label,
      color: style?.color,
    );
  }
}

/// Label + colour override for a [StatusBadge].
class StatusBadgeStyle {
  final String label;
  final Color color;

  const StatusBadgeStyle({required this.label, required this.color});
}

/// Tag chip (CLAUDE.md §10).
///
/// For categorisation and non-status labels. Deliberately distinct from
/// [StatusBadge]: pale primary tint, a 1px primary border, radius 12, 12px/w500
/// text. Lay several out with `Wrap(spacing: 6, runSpacing: 6)`.
class TagChip extends StatelessWidget {
  final String label;
  final VoidCallback? onRemove;

  const TagChip({super.key, required this.label, this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.primaryTint,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: AppTheme.primaryColor.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppTheme.primaryColor,
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: onRemove,
              child: const Icon(
                Icons.close,
                size: 14,
                color: AppTheme.primaryColor,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
