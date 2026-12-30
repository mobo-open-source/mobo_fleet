/// Reads the amounts and odometer values people type into the log forms.
///
/// Both a decimal comma and a decimal point are accepted, with or without
/// thousands separators. Text that can be read in two ways, such as `1,250`,
/// is refused with a message instead of being guessed.
class AmountInput {
  const AmountInput._();

  /// Any of the spaces and apostrophes used to group thousands, when it really
  /// stands in front of a group of three digits.
  static final RegExp _groupSpace = RegExp(
    "(?<=[0-9])[\\s\u00A0\u202F\u2009'\u2019](?=[0-9]{3}(?![0-9]))",
  );

  static final RegExp _allowed = RegExp(r'^[+-]?[0-9.,]*[0-9][0-9.,]*$');

  /// Groups of two or three digits closed by one of three, which covers both
  /// 1,234,567 and the Indian 12,34,567.
  static final RegExp _grouped = RegExp(
    r'^[0-9]{1,3}([.,][0-9]{2,3})*[.,][0-9]{3}$',
  );

  /// The value of [text], or null when it is empty, not a number, or can be
  /// read in two ways. Check [problem] first to tell these apart.
  static double? parse(String text) {
    final clean = _clean(text);
    if (!_allowed.hasMatch(clean) || _isAmbiguous(clean)) return null;

    final negative = clean.startsWith('-');
    final digits = clean.replaceFirst(RegExp(r'^[+-]'), '');
    final comma = digits.lastIndexOf(',');
    final point = digits.lastIndexOf('.');

    final int decimalAt;
    if (comma >= 0 && point >= 0) {
      decimalAt = comma > point ? comma : point;

      /// The decimal sign appears once, and everything before it is grouped
      /// with the other one.
      final whole = digits.substring(0, decimalAt);
      if (whole.contains(digits[decimalAt]) || !_grouped.hasMatch(whole)) {
        return null;
      }
    } else {
      final separator = comma >= 0 ? ',' : '.';
      final count = separator.allMatches(digits).length;
      if (count > 1) {
        if (!_grouped.hasMatch(digits)) return null;
        decimalAt = -1;
      } else {
        decimalAt = comma >= 0 ? comma : point;
      }
    }

    final whole = decimalAt < 0 ? digits : digits.substring(0, decimalAt);
    final decimals = decimalAt < 0 ? '' : digits.substring(decimalAt + 1);
    final value = double.tryParse(
      '0${whole.replaceAll(RegExp('[.,]'), '')}.${decimals}0',
    );
    if (value == null) return null;
    return negative ? -value : value;
  }

  /// What to tell the user when [text] can't be saved as a number, or null
  /// when it is fine or empty. [label] is the name of the field on the form.
  static String? problem(String label, String text) {
    final clean = _clean(text);
    if (clean.isEmpty || parse(text) != null) return null;

    if (_isAmbiguous(clean)) {
      final whole = clean.replaceAll(',', '');
      final decimal = clean.replaceAll(',', '.');
      return '$label: "${text.trim()}" can mean $whole or $decimal. '
          'Please type $whole or ${_shorten(decimal)}.';
    }
    return '$label: "${text.trim()}" is not a valid number.';
  }

  static String _clean(String text) => text.trim().replaceAll(_groupSpace, '');

  /// A single comma in front of exactly three digits: thousands in one
  /// country, decimals in another. `0,250` can only be a decimal.
  static bool _isAmbiguous(String clean) =>
      RegExp(r'^[+-]?[1-9][0-9]{0,2},[0-9]{3}$').hasMatch(clean);

  static String _shorten(String decimal) =>
      decimal.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}
