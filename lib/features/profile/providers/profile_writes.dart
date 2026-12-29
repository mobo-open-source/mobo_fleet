/// The address as the profile shows it. Its fields are saved together.
const List<String> profileAddressFields = [
  'street',
  'street2',
  'city',
  'zip',
  'state_id',
  'country_id',
];

/// Which record the shown address comes from: [privateAddress],
/// [contactAddress], or missing when it could not be read.
const String addressSource = 'address_source';

/// The employee's private address, which only HR and the user can see.
const String privateAddress = 'private';

/// The address of the user's contact, which everyone in the company can see.
const String contactAddress = 'contact';

/// One `write` that a profile change needs.
class ProfileWrite {
  const ProfileWrite(this.model, this.values, {this.isCopy = false});

  /// `res.users`, `res.partner` or `hr.employee`: always the user's own record.
  final String model;
  final Map<String, dynamic> values;

  /// Whether the profile shows this value from another record, and this one is
  /// only kept in step. Many users may not write it, which is no failure.
  final bool isCopy;
}

/// The one address to show and edit, with its [addressSource].
///
/// The employee's private address when there is one, else the contact's. They
/// are never mixed, and an edit goes back to the same place: a home address
/// must not end up on the contact. [contact] is null when it couldn't be read.
Map<String, dynamic> chooseProfileAddress({
  required Map<String, dynamic> user,
  required Map<String, dynamic>? contact,
}) {
  final private = {
    for (final field in profileAddressFields) field: user['private_$field'],
  };
  final hasPrivate =
      _hasEmployee(user) && user.containsKey('private_country_id');

  if (hasPrivate && private.values.any(_isSet)) {
    return {...private, addressSource: privateAddress};
  }
  if (contact == null) return const {};

  final own = {for (final field in profileAddressFields) field: contact[field]};
  return hasPrivate && !own.values.any(_isSet)
      ? {...private, addressSource: privateAddress}
      : {...own, addressSource: contactAddress};
}

/// Splits [changes] into what Odoo accepts or refuses on its own: every field
/// by itself, the address as one.
List<Map<String, dynamic>> profileChangeGroups(Map<String, dynamic> changes) {
  bool isAddress(String field) =>
      field == addressSource || profileAddressFields.contains(field);

  final address = {
    for (final change in changes.entries)
      if (isAddress(change.key)) change.key: change.value,
  };
  return [
    for (final change in changes.entries)
      if (!isAddress(change.key)) {change.key: change.value},
    if (address.keys.any(profileAddressFields.contains)) address,
  ];
}

/// The name of what one of the [profileChangeGroups] changes, for messages.
String profileChangeLabel(Map<String, dynamic> change) =>
    switch (change.keys.first) {
      'name' => 'Full name',
      'email' => 'Email',
      'phone' => 'Phone',
      'mobile' => 'Mobile',
      'website' => 'Website',
      'function' => 'Job title',
      'image_1920' => 'Photo',
      _ => 'Address',
    };

/// What saves [change], one of the [profileChangeGroups], given the [profile]
/// as it was read. Empty when this server has no field for it.
///
/// The value goes to the record the profile shows it from. A user with an
/// employee has a phone, a mobile and a job title there; the contact's are
/// copies then.
List<ProfileWrite> profileWritesFor(
  Map<String, dynamic> change, {
  required Map<String, dynamic> profile,
  required bool jobTitleWritable,
  required String? contactMobileField,
}) {
  final field = change.keys.first;
  final value = _toOdoo(change[field]);

  List<ProfileWrite> employeeFirst(String employeeField, String? contactField) {
    final onEmployee =
        _hasEmployee(profile) && profile.containsKey(employeeField);
    return [
      if (onEmployee) ProfileWrite('res.users', {employeeField: value}),
      if (contactField != null)
        ProfileWrite('res.partner', {contactField: value}, isCopy: onEmployee),
    ];
  }

  switch (field) {
    case 'name' || 'email' || 'image_1920':
      return [
        ProfileWrite('res.users', {field: value}),
      ];
    case 'website':
      return [
        ProfileWrite('res.partner', {field: value}),
      ];
    case 'phone':
      return employeeFirst('work_phone', 'phone');
    case 'mobile':
      return employeeFirst('mobile_phone', contactMobileField);
    case 'function':
      final onEmployee =
          _hasEmployee(profile) && profile.containsKey('job_title');
      if (!onEmployee || jobTitleWritable) {
        return employeeFirst('job_title', 'function');
      }

      /// Odoo 19 takes the title on the employee only, from HR. The employee's
      /// is the one shown as soon as it has one.
      final employeeHasTitle = _isSet(profile['job_title']);
      final onContact = ProfileWrite('res.partner', {
        'function': value,
      }, isCopy: employeeHasTitle);
      final onEmployeeRecord = ProfileWrite('hr.employee', {
        'job_title': value,
      }, isCopy: !employeeHasTitle);
      return employeeHasTitle
          ? [onEmployeeRecord, onContact]
          : [onContact, onEmployeeRecord];
    default:
      final source = change[addressSource];
      if (source == null) return const [];
      final prefix = source == privateAddress ? 'private_' : '';
      return [
        ProfileWrite(source == privateAddress ? 'res.users' : 'res.partner', {
          for (final part in profileAddressFields)
            if (change.containsKey(part)) '$prefix$part': _toOdoo(change[part]),
        }),
      ];
  }
}

/// Odoo's form of an edited value: a relation (`[id, name]`) as its id, and
/// an emptied field as `false`.
Object _toOdoo(Object? value) {
  if (value is List) return value.isEmpty ? false : value.first as Object;
  return value == null || value == '' ? false : value;
}

/// Odoo returns `false` for an empty field.
bool _isSet(Object? value) =>
    value != null && value != false && value != '' && value != 'false';

bool _hasEmployee(Map<String, dynamic> profile) {
  final employee = profile['employee_id'];
  return employee is List && employee.isNotEmpty;
}
