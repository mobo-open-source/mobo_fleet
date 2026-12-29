import 'dart:convert';

import 'package:flutter/services.dart';

/// [value] the way a person writes it: `1500` rather than `1500.0`.
String plainNumber(num value) {
  final isWhole = value == value.truncateToDouble() && value.abs() < 1e15;
  return isWhole ? value.toStringAsFixed(0) : value.toString();
}

/// Odoo's HTML notes as plain text, with their line breaks, for the note field.
String notesToText(String html) {
  final text = html
      // Line breaks in the HTML source show as spaces, like in a browser.
      .replaceAll(RegExp(r'\s+'), ' ')
      // Odoo writes an empty line as a paragraph holding only a break.
      .replaceAll(
        RegExp(r'<br[^>]*>\s*(?=</(?:p|div|li|h[1-6])>)', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'<br[^>]*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '- ')
      .replaceAll(RegExp(r'</t[dh]>', caseSensitive: false), ' ')
      .replaceAll(
        RegExp(
          r'</(?:p|div|li|h[1-6]|tr|blockquote|pre)>',
          caseSensitive: false,
        ),
        '\n',
      )
      .replaceAll(RegExp(r'<[^>]*>'), '');
  return _unescape(
    text,
  ).split('\n').map((line) => line.trim()).join('\n').trim();
}

/// Text typed in the note field as the HTML Odoo stores: a paragraph per line.
String textToNotes(String text) {
  const escape = HtmlEscape(HtmlEscapeMode.element);
  return text.trim().split('\n').map((line) {
    final content = line.trim();
    return '<p>${content.isEmpty ? '<br>' : escape.convert(content)}</p>';
  }).join();
}

/// Whether [html] has bold text, lists, links or the like, which are lost when
/// the note is saved from a plain text field.
bool hasNoteFormatting(String html) => RegExp(
  r'<(?!(?:p|br|div|span)\b)[a-z]',
  caseSensitive: false,
).hasMatch(html);

String _unescape(String text) {
  const names = {
    'nbsp': ' ',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'amp': '&',
  };
  return text
      .replaceAllMapped(
        RegExp(r'&(#x[0-9a-f]+|#\d+|\w+);', caseSensitive: false),
        (match) {
          final entity = match[1]!.toLowerCase();
          if (!entity.startsWith('#')) return names[entity] ?? match[0]!;
          final code = entity.startsWith('#x')
              ? int.tryParse(entity.substring(2), radix: 16)
              : int.tryParse(entity.substring(1));
          return code == null || code > 0x10FFFF
              ? match[0]!
              : String.fromCharCode(code);
        },
      )
      .replaceAll('\u00a0', ' ');
}

/// What an open picker says when it has nothing to show. A [failed] load must
/// not look like there are no [items].
String emptyPickerText(String items, {required bool failed}) => failed
    ? "Couldn't load $items. Close and open the list to retry."
    : 'No data found';

/// Lets a number field take digits and, unless [decimals] is false, one decimal
/// point.
///
/// Text that would not be a number is refused as a whole. Taking out the wrong
/// characters instead would turn `1500.0` into `15000`.
class NumberInputFormatter extends TextInputFormatter {
  const NumberInputFormatter({this.decimals = true});

  final bool decimals;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var text = newValue.text;

    /// Many number keyboards only have a comma. Pasted text keeps its commas
    /// and is refused: `1,500` could mean two different numbers.
    if (text.length == oldValue.text.length + 1) {
      text = text.replaceAll(',', '.');
    }
    final pattern = decimals ? r'^-?\d*\.?\d*$' : r'^-?\d*$';
    if (!RegExp(pattern).hasMatch(text)) return oldValue;
    return newValue.copyWith(text: text);
  }
}
