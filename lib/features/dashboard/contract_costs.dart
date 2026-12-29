/// Prices contracts (`fleet.vehicle.log.contract` rows) the way Odoo's Costs
/// Analysis report does, so that the two agree:
///  * the one-off `amount` counts on the cost `date`, and not at all without
///    one;
///  * a `daily` cost counts for each day the contract runs;
///  * a `monthly` cost counts once for every month the contract touches;
///  * a `yearly` cost counts in the month of the cost `date`, when the
///    contract runs on the first of that month.
class ContractCosts {
  const ContractCosts._();

  /// The fields a row needs.
  static const List<String> fields = [
    'amount',
    'date',
    'start_date',
    'expiration_date',
    'cost_generated',
    'cost_frequency',
  ];

  /// What [contracts] cost from [from] to [to], both included and in the same
  /// month.
  ///
  /// Monthly and yearly costs are billed per month, so they only count when
  /// the period is a [wholeMonth].
  static num inPeriod(
    List<Map<String, dynamic>> contracts,
    DateTime from,
    DateTime to, {
    required bool wholeMonth,
  }) {
    final first = _day(from);
    final last = _day(to);
    num total = 0;
    for (final contract in contracts) {
      final date = _parse(contract['date']);
      if (date != null && !date.isBefore(first) && !date.isAfter(last)) {
        total += _number(contract['amount']);
      }
      total += _recurring(contract, first, last, wholeMonth: wholeMonth);
    }
    return total;
  }

  /// The recurring cost of [contracts] from their start up to the end of the
  /// month [until] is in.
  static num recurringUntil(
    List<Map<String, dynamic>> contracts,
    DateTime until,
  ) {
    final lastMonth = DateTime.utc(until.year, until.month);
    num total = 0;
    for (final contract in contracts) {
      final start = _parse(contract['start_date']);
      final expiry = _parse(contract['expiration_date']);
      if (start == null || expiry == null) continue;
      for (
        var month = DateTime.utc(start.year, start.month);
        !month.isAfter(lastMonth) && !month.isAfter(expiry);
        month = DateTime.utc(month.year, month.month + 1)
      ) {
        total += _recurring(
          contract,
          month,
          DateTime.utc(month.year, month.month + 1, 0),
          wholeMonth: true,
        );
      }
    }
    return total;
  }

  static num _recurring(
    Map<String, dynamic> contract,
    DateTime first,
    DateTime last, {
    required bool wholeMonth,
  }) {
    final cost = _number(contract['cost_generated']);
    final start = _parse(contract['start_date']);
    final expiry = _parse(contract['expiration_date']);
    if (cost == 0 || start == null || expiry == null) return 0;

    final frequency = contract['cost_frequency'];
    if (frequency == 'daily') {
      /// Odoo doesn't count the expiration day itself.
      final from = start.isAfter(first) ? start : first;
      final dayAfter = last.add(const Duration(days: 1));
      final to = expiry.isBefore(dayAfter) ? expiry : dayAfter;
      final days = to.difference(from).inDays;
      return days > 0 ? cost * days : 0;
    }

    if (!wholeMonth) return 0;
    final month = DateTime.utc(first.year, first.month);
    if (frequency == 'monthly') {
      final runs =
          !month.isBefore(DateTime.utc(start.year, start.month)) &&
          !month.isAfter(expiry);
      return runs ? cost : 0;
    }
    if (frequency == 'yearly') {
      final runs = !month.isBefore(start) && !month.isAfter(expiry);
      final date = _parse(contract['date']);
      return runs && date?.month == month.month ? cost : 0;
    }
    return 0;
  }

  static num _number(Object? value) => value is num ? value : 0;

  /// Days are kept in UTC, where each has 24 hours: counted in local time, a
  /// month with a clock change would come out a day short.
  static DateTime _day(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  static DateTime? _parse(Object? value) {
    final date = value is String ? DateTime.tryParse(value) : null;
    return date == null ? null : _day(date);
  }
}
