/// Converts the contract's Terms and Conditions between the HTML Odoo stores
/// and the plain text the form edits.
class ContractTerms {
  /// The terms as plain text, with one line per paragraph.
  final String text;

  /// True when the HTML holds more than plain paragraphs (bold, lists, links,
  /// tables and so on), which saving the plain text would destroy.
  final bool hasFormatting;

  const ContractTerms._(this.text, this.hasFormatting);

  static final RegExp _tag = RegExp(r'<\s*(/?)\s*([a-zA-Z][a-zA-Z0-9]*)[^>]*>');
  static const Set<String> _plainTags = {'p', 'br', 'div', 'span'};

  /// Reads the value of the `notes` field, which is `false` when empty.
  factory ContractTerms.fromOdoo(dynamic value) {
    if (value is! String || value.trim().isEmpty) {
      return const ContractTerms._('', false);
    }

    var formatted = false;
    for (final tag in _tag.allMatches(value)) {
      if (!_plainTags.contains(tag.group(2)!.toLowerCase()) ||
          _hasVisibleStyle(tag.group(0)!)) {
        formatted = true;
        break;
      }
    }

    final text = value
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(
          RegExp(
            r'<(p|div|li)[^>]*>\s*<br\s*/?>\s*</\1>',
            caseSensitive: false,
          ),
          '\n',
        )
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</(p|div|li|tr|h[1-6])\s*>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAllMapped(RegExp(r'&(#x?[0-9a-fA-F]+|[a-z]+);'), _entity)
        .split('\n')
        .map((line) => line.trim())
        .join('\n')
        .trim();
    return ContractTerms._(text, formatted);
  }

  /// [text] as HTML, keeping its line breaks, or `false` when it is empty.
  static dynamic toOdoo(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final escaped = trimmed
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll(RegExp(r'\r?\n'), '<br>');
    return '<p>$escaped</p>';
  }

  /// Whether the tag sets a style other than its spacing.
  static bool _hasVisibleStyle(String tag) {
    final style = RegExp(
      r'''style\s*=\s*("[^"]*"|'[^']*')''',
      caseSensitive: false,
    ).firstMatch(tag)?.group(1);
    if (style == null) return false;
    return style
        .substring(1, style.length - 1)
        .split(';')
        .map((rule) => rule.trim().toLowerCase())
        .any(
          (rule) =>
              rule.isNotEmpty &&
              !rule.startsWith('margin') &&
              !rule.startsWith('padding'),
        );
  }

  static String _entity(Match match) {
    final name = match.group(1)!;
    if (name.startsWith('#')) {
      final hex = name.startsWith('#x');
      final code = int.tryParse(
        name.substring(hex ? 2 : 1),
        radix: hex ? 16 : 10,
      );
      return code == null || code > 0x10FFFF
          ? match.group(0)!
          : String.fromCharCode(code);
    }
    return switch (name) {
      'nbsp' => ' ',
      'amp' => '&',
      'lt' => '<',
      'gt' => '>',
      'quot' => '"',
      'apos' => "'",
      _ => match.group(0)!,
    };
  }
}
