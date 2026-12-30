import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/activity/amount_input.dart';

void main() {
  test('reads a decimal comma and a decimal point alike', () {
    expect(AmountInput.parse('250,50'), 250.5);
    expect(AmountInput.parse('250.50'), 250.5);
    expect(AmountInput.parse('0,250'), 0.25);
    expect(AmountInput.parse(' 1250 '), 1250);
    expect(AmountInput.parse('-12,5'), -12.5);
  });

  test('reads thousands separators', () {
    expect(AmountInput.parse('1.250,50'), 1250.5);
    expect(AmountInput.parse('1,250.50'), 1250.5);
    expect(AmountInput.parse('1,234,567'), 1234567);
    expect(AmountInput.parse('12,34,567.5'), 1234567.5);
    expect(AmountInput.parse('1 250,50'), 1250.5);
    expect(AmountInput.parse("1'250.50"), 1250.5);
  });

  test('a comma that can mean two things is refused, with both readings', () {
    expect(AmountInput.parse('1,250'), isNull);
    expect(
      AmountInput.problem('Cost', '1,250'),
      allOf(contains('1250'), contains('1.25')),
    );
  });

  test('what is not a number is refused, never read as 0', () {
    for (final text in ['abc', '12a', '1,2,3', '1.2.3', ',', '-', '1,25.0,1']) {
      expect(AmountInput.parse(text), isNull, reason: text);
      expect(AmountInput.problem('Cost', text), contains('Cost'), reason: text);
    }
  });

  test('an empty field is not a problem', () {
    expect(AmountInput.parse(''), isNull);
    expect(AmountInput.problem('Cost', '  '), isNull);
  });

  test('numbers the way Odoo returns them are read back unchanged', () {
    for (final value in [0.0, 12.5, 1250.0, 1250.125, 1234567.89]) {
      expect(AmountInput.parse(value.toString()), value);
    }
  });
}
