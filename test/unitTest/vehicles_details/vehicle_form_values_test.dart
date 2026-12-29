import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/vehicles_details/vehicle_form_values.dart';

void main() {
  test('whole numbers are written without a decimal point', () {
    expect(plainNumber(1500.0), '1500');
    expect(plainNumber(120.75), '120.75');
    expect(plainNumber(0), '0');
  });

  group('number fields', () {
    String typed(String before, String after, {bool decimals = true}) =>
        NumberInputFormatter(decimals: decimals)
            .formatEditUpdate(
              TextEditingValue(text: before),
              TextEditingValue(text: after),
            )
            .text;

    test('deleting a digit of 1500.0 never makes it 10 times bigger', () {
      expect(typed('1500.0', '1500.'), '1500.');
      expect(typed('1500.5', '150.5'), '150.5');
    });

    test('a typed comma is a decimal point', () {
      expect(typed('12', '12,'), '12.');
      expect(typed('12.5', '12.5,'), '12.5');
    });

    test('pasted text that is not one plain number is refused', () {
      expect(typed('', '1,500'), '');
      expect(typed('7', '12 km'), '7');
    });

    test('a whole-number field takes no decimals', () {
      expect(typed('5', '5.', decimals: false), '5');
      expect(typed('5', '52', decimals: false), '52');
    });
  });

  group('notes', () {
    test('HTML becomes readable text with its line breaks', () {
      expect(
        notesToText('<p>Tyres &amp; oil</p><p><br></p><ul><li>May</li></ul>'),
        'Tyres & oil\n\n- May',
      );
      expect(notesToText('one<br/>two'), 'one\ntwo');
    });

    test('text keeps its lines and special characters', () {
      const text = 'Load < 3 t & tow\n\nSecond line';
      expect(
        textToNotes(text),
        '<p>Load &lt; 3 t &amp; tow</p><p><br></p><p>Second line</p>',
      );
      expect(notesToText(textToNotes(text)), text);
    });

    test('formatting that a text field would lose is noticed', () {
      expect(hasNoteFormatting('<p>plain<br></p>'), isFalse);
      expect(hasNoteFormatting('<p>a <b>bold</b> word</p>'), isTrue);
      expect(hasNoteFormatting('<ul><li>one</li></ul>'), isTrue);
    });
  });
}
