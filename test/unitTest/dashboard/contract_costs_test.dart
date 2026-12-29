import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/dashboard/contract_costs.dart';

void main() {
  Map<String, dynamic> contract(
    String frequency, {
    String start = '2026-01-15',
    Object expiry = '2026-06-10',
    Object date = false,
    double amount = 0,
  }) => {
    'amount': amount,
    'date': date,
    'start_date': start,
    'expiration_date': expiry,
    'cost_generated': 10.0,
    'cost_frequency': frequency,
  };

  num inMonth(Map<String, dynamic> row, int month) => ContractCosts.inPeriod(
    [row],
    DateTime(2026, month, 1),
    DateTime(2026, month + 1, 0),
    wholeMonth: true,
  );

  test('a monthly cost counts in every month the contract touches', () {
    final row = contract('monthly');
    expect(
      [for (var m = 1; m <= 7; m++) inMonth(row, m)],
      [
        10, 10, 10, 10, 10, 10, 0, //
      ],
    );
  });

  test('a daily cost counts per day, without the expiration day', () {
    final row = contract('daily');
    expect(inMonth(row, 1), 170);
    expect(inMonth(row, 3), 310);
    expect(inMonth(row, 6), 90);
  });

  test('a yearly cost counts in the month of the cost date', () {
    final row = contract('yearly', date: '2025-03-20');
    expect(inMonth(row, 3), 10);
    expect(inMonth(row, 4), 0);
  });

  test('the one-off cost needs a cost date', () {
    expect(inMonth(contract('no', amount: 500), 1), 0);
    expect(inMonth(contract('no', amount: 500, date: '2026-02-02'), 2), 500);
  });

  test('a single day has no monthly cost', () {
    final day = DateTime(2026, 2, 2);
    num cost(String frequency) => ContractCosts.inPeriod(
      [contract(frequency)],
      day,
      day,
      wholeMonth: false,
    );
    expect(cost('monthly'), 0);
    expect(cost('daily'), 10);
  });

  test('the cost so far leaves out the months to come', () {
    final until = DateTime(2026, 3, 31);
    final row = contract('monthly', expiry: '2030-01-14');
    expect(ContractCosts.recurringUntil([row], until), 30);
  });

  test('a contract without an end has no recurring cost, as in Odoo', () {
    final row = contract('monthly', expiry: false);
    expect(ContractCosts.recurringUntil([row], DateTime(2026, 3, 31)), 0);
  });
}
