import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'odoo_session_manager.dart';

/// Resolves which `fleet.service.type` records count as *fuel* on this
/// database.
///
/// Odoo has had no notion of a fuel log since v14, when `fleet.vehicle.log.fuel`
/// was merged into `fleet.vehicle.log.services`. `fleet.service.type.category`
/// offers only `contract` and `service` — there is no `fuel` value to filter
/// on — and the base `fleet` module ships just two service types (Omnium and
/// Leasing, both contracts). "Refueling" and every other type live in the
/// module's *demo* data, so a production database usually has none of them.
///
/// The app used to infer fuel from the type's name
/// (`['service_type_id.name', 'ilike', 'fuel']`), which is wrong three ways:
/// it misses Odoo's own "Refueling" type, it matches the repair types "Fuel
/// Injector Replacement" and "Fuel Pump Replacement", and `name` is
/// `translate=True`, so it collapses entirely on a non-English database.
///
/// The mapping is therefore resolved by **id**, never by name:
///  * the default is Odoo's own `fleet.type_service_refueling`, resolved
///    through its external ID so no translated string is involved;
///  * an admin can nominate any other service types in Settings, which is what
///    makes the feature work on a database that never loaded demo data.
class FleetFuelTypes {
  const FleetFuelTypes._();

  /// Odoo's own refuelling service type, as `module` + `name`.
  static const String _refuellingModule = 'fleet';
  static const String _refuellingXmlId = 'type_service_refueling';

  /// Admin-nominated ids are scoped per database — a `fleet.service.type` id
  /// means nothing on a different Odoo instance, and the same install is
  /// routinely pointed at more than one.
  static const String _prefsPrefix = 'fuel_service_type_ids';

  static List<int>? _resolved;
  static Future<List<int>>? _probe;

  /// Goes up whenever the resolved set is dropped, so a lookup that started
  /// before can't store its answer for another account or an older choice.
  static int _generation = 0;

  /// Every service-type id that counts as fuel, ascending and de-duplicated.
  ///
  /// An empty list means "no fuel types are configured here" — a real answer.
  /// Callers must treat it as *match nothing* themselves rather than handing
  /// Odoo `('service_type_id', 'in', [])`, whose empty-list semantics this code
  /// deliberately does not rely on.
  ///
  /// Throws when Odoo can't be asked; the next call then asks again.
  static Future<List<int>> ids() {
    final known = _resolved;
    if (known != null) return Future.value(known);
    return _probe ??= _resolve();
  }

  /// The ids an admin picked, without Odoo's default — used to seed the
  /// Settings picker's checkboxes.
  static Future<List<int>> customIds() async {
    final prefs = await SharedPreferences.getInstance();
    return _readCustom(prefs, await _prefsKey());
  }

  /// Replaces the admin-nominated set and drops the resolved cache so the next
  /// query reflects the change.
  static Future<void> setCustomIds(List<int> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      await _prefsKey(),
      ids.where((e) => e > 0).toSet().map((e) => e.toString()).toList(),
    );
    reset();

    /// Fuel vs Service & Repair split changes — refresh the dashboard.
    OdooSessionManager.notifyDashboardDataChanged();
  }

  static Future<String> _prefsKey() async {
    final prefs = await SharedPreferences.getInstance();
    final db = prefs.getString('database');
    return (db == null || db.isEmpty) ? _prefsPrefix : '${_prefsPrefix}_$db';
  }

  static List<int> _readCustom(SharedPreferences prefs, String key) {
    final raw = prefs.getStringList(key) ?? const <String>[];
    return raw
        .map((e) => int.tryParse(e) ?? -1)
        .where((e) => e > 0)
        .toSet()
        .toList();
  }

  static Future<List<int>> _resolve() async {
    final generation = _generation;
    try {
      final prefs = await SharedPreferences.getInstance();
      final ids = <int>{..._readCustom(prefs, await _prefsKey())};

      final int? refuelling = await _lookupRefuellingId();
      if (refuelling != null) ids.add(refuelling);

      final sorted = ids.toList()..sort();
      if (generation == _generation) _resolved = sorted;
      return sorted;
    } finally {
      if (generation == _generation) _probe = null;
    }
  }

  /// Resolves `fleet.type_service_refueling` to its id.
  ///
  /// Goes through `ir.model.data.check_object_reference` rather than reading
  /// `ir.model.data` directly: that model grants `base.group_user` no read
  /// access at all (`0,0,0,0`), so a `search_read` would raise for every
  /// ordinary fleet user. The method looks the row up in raw SQL and then
  /// confirms the caller can actually read the target record, returning
  /// `[model, false]` when they can't.
  ///
  /// A `ValueError` from the server just means this database never loaded the
  /// fleet demo data — the normal case in production, and not an error. Every
  /// other failure goes through: it says nothing about the fuel types.
  static Future<int?> _lookupRefuellingId() async {
    try {
      final result = await OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'ir.model.data',
        'method': 'check_object_reference',
        'args': [_refuellingModule, _refuellingXmlId],
        'kwargs': {},
      });

      if (result is List && result.length > 1) {
        final resId = result[1];
        if (resId is int && resId > 0) return resId;
      }
    } on OdooSessionExpiredException {
      rethrow;
    } on OdooException {
      /// Not found or not readable — fall back to whatever the admin set.
    }
    return null;
  }

  /// Forgets the resolved set. Call on logout/account switch; the stored
  /// per-database preference is intentionally kept so returning to the same
  /// database restores the admin's configuration.
  static void reset() {
    _generation++;
    _resolved = null;
    _probe = null;
  }
}
