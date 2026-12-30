import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'odoo_session_manager.dart';

/// Decides which `res.partner` records the Drivers list shows.
///
/// Odoo has no "is a driver" flag: `fleet.vehicle.driver_id` is a plain
/// many2one to `res.partner`, so an unfiltered partner query returns every
/// customer, vendor and company as well. A partner counts as a driver when it
///  * is the current or future driver of a vehicle,
///  * appears in a vehicle's assignation history, or
///  * carries the `Driver` partner tag, which the app adds to every driver it
///    creates so a new driver is listed before they are ever assigned.
///
/// The driver *pickers* deliberately stay unrestricted — assigning a partner
/// to a vehicle is how an existing contact becomes a driver in the first
/// place.
class FleetDrivers {
  const FleetDrivers._();

  static const String _tagName = 'Driver';

  /// The tag id is scoped per database, like [FleetFuelTypes]'s ids — a
  /// `res.partner.category` id means nothing on another Odoo instance — and
  /// the tag is looked up by id afterwards because its name is translatable.
  static const String _tagPrefsPrefix = 'driver_partner_tag_id';

  static Future<String> _tagKey() async {
    final prefs = await SharedPreferences.getInstance();
    final db = prefs.getString('database');
    return (db == null || db.isEmpty)
        ? _tagPrefsPrefix
        : '${_tagPrefsPrefix}_$db';
  }

  /// Domain restricting `res.partner` to drivers. Never empty and never hands
  /// Odoo an `in []` list: when nothing qualifies it matches nothing.
  static Future<List<dynamic>> domain() async {
    final ids = <int>{
      ...await _driverIds('fleet.vehicle', const [
        'driver_id',
        'future_driver_id',
      ]),
      ...await _driverIds('fleet.vehicle.assignation.log', const ['driver_id']),
    };
    final int? tagId = await _existingTagId();

    final leaves = <List<dynamic>>[
      if (ids.isNotEmpty) ['id', 'in', ids.toList()],
      if (tagId != null)
        [
          'category_id',
          'in',
          [tagId],
        ],
    ];
    if (leaves.isEmpty) {
      return [
        ['id', '=', 0],
      ];
    }
    if (leaves.length == 1) return leaves;
    return ['|', ...leaves];
  }

  /// Tag id to attach to a newly created driver, creating the tag when this
  /// database does not have one yet. Null if the user may not create tags —
  /// the driver is still created, and shows once assigned to a vehicle.
  static Future<int?> ensureTagId() async {
    final existing = await _existingTagId();
    if (existing != null) return existing;
    try {
      final id =
          await OdooSessionManager.callKwWithCompany({
                'model': 'res.partner.category',
                'method': 'create',
                'args': [
                  {'name': _tagName},
                ],
                'kwargs': {},
              })
              as int;
      await _rememberTag(id);
      return id;
    } on OdooException {
      return null;
    }
  }

  static Future<void> _rememberTag(int id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(await _tagKey(), id);
  }

  /// The tag this database already has: the one used before or, on a phone that
  /// has not used it yet, the one with its name.
  static Future<int?> _existingTagId() async {
    final prefs = await SharedPreferences.getInstance();
    final known = prefs.getInt(await _tagKey());
    try {
      final found = known == null ? null : await _findTag(['id', '=', known]);
      if (found != null) return found;

      final named = await _findTag(['name', '=', _tagName]);
      if (named != null) await _rememberTag(named);
      return named;
    } on OdooException {
      return null;
    }
  }

  static Future<int?> _findTag(List<dynamic> condition) async {
    final List<dynamic> ids = await OdooSessionManager.callKwWithCompany({
      'model': 'res.partner.category',
      'method': 'search',
      'args': [
        [condition],
      ],
      'kwargs': {'limit': 1},
    });
    return ids.isEmpty ? null : ids.first as int;
  }

  /// Distinct partner ids found in [fields] of [model]. A source that cannot
  /// be read (module or access rights missing) contributes nothing rather
  /// than failing the whole list. A lost connection does fail it: the drivers
  /// would otherwise seem to be gone.
  static Future<Set<int>> _driverIds(String model, List<String> fields) async {
    try {
      final List rows = await OdooSessionManager.callKwWithCompany({
        'model': model,
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            for (int i = 0; i < fields.length - 1; i++) '|',
            for (final f in fields) [f, '!=', false],
          ],
          'fields': fields,
        },
      });
      return {
        for (final row in rows)
          for (final f in fields)
            if (row[f] is List && (row[f] as List).first is int)
              (row[f] as List).first as int,
      };
    } on OdooSessionExpiredException {
      rethrow;
    } on OdooException {
      return <int>{};
    }
  }
}
