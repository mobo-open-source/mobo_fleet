import 'package:flutter/material.dart';

/// Shows [builder]'s sheet in a way that suits the current orientation: a
/// modal bottom sheet in portrait (unchanged), a centred dialog in landscape,
/// where a tall sheet sliding up from the bottom edge would eat nearly the
/// whole (short) screen while leaving most of the (wide) screen unused.
///
/// [builder] receives `isDialog` so the sheet can drop its bottom-sheet-only
/// chrome (drag handle, top-only rounding, full-height sizing).
Future<T?> showAdaptiveSheet<T>({
  required BuildContext context,
  required Widget Function(bool isDialog) builder,
  bool dismissible = true,
}) {
  final isLandscape =
      MediaQuery.orientationOf(context) == Orientation.landscape;

  if (isLandscape) {
    return showDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      barrierColor: Colors.black54,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 56, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: builder(true),
        ),
      ),
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isDismissible: dismissible,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => builder(false),
  );
}
