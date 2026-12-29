import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/add_contracts/contract_terms.dart';

void main() {
  test('plain paragraphs are read as lines and written back', () {
    final terms = ContractTerms.fromOdoo('<p>Tyres &amp; oil<br>Yearly</p>');
    expect(terms.text, 'Tyres & oil\nYearly');
    expect(terms.hasFormatting, isFalse);
    expect(
      ContractTerms.toOdoo(terms.text),
      '<p>Tyres &amp; oil<br>Yearly</p>',
    );
  });

  test('formatting that would be lost is noticed', () {
    for (final html in [
      '<p>Only <b>tyres</b></p>',
      '<ul><li>Tyres</li></ul>',
      '<p style="color: red">Tyres</p>',
    ]) {
      expect(ContractTerms.fromOdoo(html).hasFormatting, isTrue, reason: html);
    }
    expect(
      ContractTerms.fromOdoo(
        '<p style="margin-bottom: 0px">Tyres</p>',
      ).hasFormatting,
      isFalse,
    );
  });

  test('empty terms are empty in Odoo too', () {
    expect(ContractTerms.fromOdoo(false).text, '');
    expect(ContractTerms.toOdoo('  '), false);
  });

  test('typed characters are not taken for HTML', () {
    expect(ContractTerms.toOdoo('a < b'), '<p>a &lt; b</p>');
  });
}
