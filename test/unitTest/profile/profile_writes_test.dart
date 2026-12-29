import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/profile/providers/profile_writes.dart';

/// Which record a profile change is written to, and with what.
void main() {
  const employee = {
    'employee_id': [7, 'User'],
    'job_title': 'Driver',
    'work_phone': '100',
    'mobile_phone': '200',
  };
  const noEmployee = {'employee_id': false, 'job_title': false};

  /// The writes as "model {values}", copies in brackets.
  List<String> writes(
    Map<String, dynamic> change, {
    Map<String, dynamic> profile = employee,
    bool jobTitleWritable = true,
    String? contactMobileField = 'mobile',
  }) => [
    for (final write in profileWritesFor(
      change,
      profile: profile,
      jobTitleWritable: jobTitleWritable,
      contactMobileField: contactMobileField,
    ))
      write.isCopy
          ? '(${write.model} ${write.values})'
          : '${write.model} ${write.values}',
  ];

  test('phone and mobile go where the profile shows them from', () {
    expect(writes({'phone': '5'}), [
      'res.users {work_phone: 5}',
      '(res.partner {phone: 5})',
    ]);
    expect(writes({'phone': '5'}, profile: noEmployee), [
      'res.partner {phone: 5}',
    ]);
    expect(writes({'mobile': '5'}, contactMobileField: null), [
      'res.users {mobile_phone: 5}',
    ]);
    expect(
      writes({'mobile': '5'}, profile: noEmployee, contactMobileField: null),
      isEmpty,
    );
  });

  test('the job title follows what the Odoo version lets write', () {
    expect(writes({'function': 'Boss'}), [
      'res.users {job_title: Boss}',
      '(res.partner {function: Boss})',
    ]);
    expect(writes({'function': 'Boss'}, jobTitleWritable: false), [
      'hr.employee {job_title: Boss}',
      '(res.partner {function: Boss})',
    ]);
  });

  test('an emptied field is sent as false, a relation as its id', () {
    expect(writes({'website': ''}), ['res.partner {website: false}']);
    expect(
      writes({
        'country_id': [20, 'Belgium'],
        'state_id': false,
        addressSource: contactAddress,
      }),
      ['res.partner {state_id: false, country_id: 20}'],
    );
  });

  group('the address shown', () {
    Map<String, dynamic> address(String prefix, Object street) => {
      for (final field in profileAddressFields) '$prefix$field': false,
      '${prefix}street': street,
    };

    test('is the private one when there is one, and never a mix', () {
      final shown = chooseProfileAddress(
        user: {...employee, ...address('private_', 'Home Lane 5')},
        contact: {...address('', 'Office Road 1'), 'city': 'Brussels'},
      );
      expect(shown['street'], 'Home Lane 5');
      expect(shown['city'], isFalse);
      expect(shown[addressSource], privateAddress);
    });

    test('is the contact\'s otherwise, and is edited there', () {
      final shown = chooseProfileAddress(
        user: {...employee, ...address('private_', false)},
        contact: address('', 'Office Road 1'),
      );
      expect(shown['street'], 'Office Road 1');
      expect(shown[addressSource], contactAddress);
    });

    test('has no source when it could not be read, and can\'t be edited', () {
      expect(chooseProfileAddress(user: noEmployee, contact: null), isEmpty);
      expect(writes({'street': 'x', addressSource: null}), isEmpty);
    });
  });

  test('changes are split, the address stays together', () {
    expect(
      profileChangeGroups({
        'name': 'A',
        'street': 'S',
        'phone': '5',
        'city': 'C',
        addressSource: contactAddress,
      }),
      [
        {'name': 'A'},
        {'phone': '5'},
        {'street': 'S', 'city': 'C', addressSource: contactAddress},
      ],
    );
  });
}
