/// `fleet.vehicle.log.contract.cost_frequency` — how often the contract's
/// recurring cost is charged. Odoo requires it and defaults it to `monthly`.
class ContractCostFrequency {
  const ContractCostFrequency._();

  static const String none = 'no';
  static const String daily = 'daily';
  static const String weekly = 'weekly';
  static const String monthly = 'monthly';
  static const String yearly = 'yearly';

  /// Odoo's own default for a new contract.
  static const String defaultValue = monthly;

  /// Selection values in Odoo's order, with their labels.
  static const List<(String value, String label)> options = [
    (none, 'No'),
    (daily, 'Daily'),
    (weekly, 'Weekly'),
    (monthly, 'Monthly'),
    (yearly, 'Yearly'),
  ];

  /// Display label for a raw Odoo value; empty for an unknown/blank one.
  static String label(String? value) {
    for (final o in options) {
      if (o.$1 == value) return o.$2;
    }
    return '';
  }
}
