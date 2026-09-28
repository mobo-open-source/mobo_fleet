import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// §6 — the required-field marker: a red bold `" *"` appended to the label.
///
/// Only colour and weight are set, so the marker inherits the label's font
/// size and family and stays visually attached to it.
const TextSpan kRequiredMarker = TextSpan(
  text: ' *',
  style: TextStyle(
    color: StatusColors.red,
    fontWeight: FontWeight.bold,
  ),
);

/// Builds a field label, appending the §6 required marker when [isRequired].
///
/// Returns a plain [Text] when the field is optional, so nothing changes for
/// the labels that already read correctly.
///
/// Use this from a screen's own label helper so every form renders the marker
/// identically instead of hand-writing a `"Name *"` string (which cannot be
/// coloured) or a bespoke `Row`.
Text buildFieldLabel(
  String text, {
  required TextStyle style,
  bool isRequired = false,
  TextAlign? textAlign,
  int? maxLines,
  TextOverflow? overflow,
}) {
  if (!isRequired) {
    return Text(
      text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }

  return Text.rich(
    TextSpan(
      text: text,
      style: style,
      children: const <InlineSpan>[kRequiredMarker],
    ),
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
  );
}

/// A field label widget for new form code (§2 label typography, §6 marker).
class FieldLabel extends StatelessWidget {
  final String text;
  final bool isRequired;

  /// §2 — 16 is the field-label size; pass 14 for a secondary label.
  final double fontSize;

  /// §2 — bold when emphasised, normal otherwise.
  final FontWeight fontWeight;
  final Color? color;

  const FieldLabel(
    this.text, {
    super.key,
    this.isRequired = false,
    this.fontSize = 16,
    this.fontWeight = FontWeight.normal,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return buildFieldLabel(
      text,
      isRequired: isRequired,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color ?? AppTheme.labelColor(isDark),
      ),
    );
  }
}
