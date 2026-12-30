import 'package:intl/intl.dart';

/// The app-wide *display* format for dates: `dd/MM/yyyy`.
///
/// Display only. Values sent to or read from Odoo stay in its ISO
/// `yyyy-MM-dd` form (controllers, RPC payloads, domains) — always format at
/// the point a date is shown, never in the stored value.
class AppDate {
  const AppDate._();

  static final DateFormat _display = DateFormat('dd/MM/yyyy');

  /// `dd/MM/yyyy`, or [empty] when [date] is null.
  static String format(DateTime? date, {String empty = '-'}) =>
      date == null ? empty : _display.format(date);

  /// Re-formats an Odoo date string (`2026-10-03`, or a datetime such as
  /// `2026-10-03 14:20:00` / `2026-10-03T14:20:00`) for display.
  ///
  /// Null, empty, `false`, or `-` yield [empty]. Text that isn't a date is
  /// returned unchanged rather than being lost.
  static String fromString(String? value, {String empty = '-'}) {
    final text = value?.trim();
    if (text == null || text.isEmpty || text == 'false' || text == '-') {
      return empty;
    }
    final parsed = DateTime.tryParse(text);
    return parsed == null ? text : _display.format(parsed);
  }
}
