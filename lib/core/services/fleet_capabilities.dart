import 'package:mobo_projects/core/services/odoo_session_manager.dart';

/// Optional-module capability probes for the connected Odoo database.
///
/// `driver_employee_id`, `future_driver_employee_id`, `purchaser_employee_id`
/// and `fleet.vehicle.assignation.log.attachment_number` are all declared by
/// the optional `hr_fleet` bridge module, not by core `fleet`. Naming any of
/// them in a `search_read`/`read`/`write` against a database that doesn't have
/// `hr_fleet` makes Odoo raise `Invalid field ... on model ...`, which fails
/// the *entire* call — so every field list and write payload that mentions one
/// has to be built conditionally off [hasHrFleet] rather than assuming it.
///
/// The probe is a `fields_get` rather than the `ir.module.module` lookup used
/// in `app_entry.dart`, because `ir.module.module` is only readable by
/// `base.group_system`: a plain fleet user querying it gets an AccessError,
/// which would be indistinguishable here from "the module isn't installed".
/// `fields_get` is readable by anyone who can read the model itself.
class FleetCapabilities {
  const FleetCapabilities._();

  static bool? _hasHrFleet;
  static Future<bool>? _probe;

  /// Whether `hr_fleet` is installed on the connected database.
  ///
  /// Resolved once per app session and cached in memory; concurrent callers
  /// share the one in-flight probe. Deliberately not persisted — the value is
  /// per-database, and one tiny `fields_get` per session is cheaper than
  /// reasoning about a stale cache after a server-side install or an account
  /// switch.
  static Future<bool> hasHrFleet() {
    final known = _hasHrFleet;
    if (known != null) return Future.value(known);
    return _probe ??= _probeHrFleet();
  }

  static Future<bool> _probeHrFleet() async {
    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.vehicle',
        'method': 'fields_get',
        'args': [
          ['driver_employee_id'],
          ['type'],
        ],
        'kwargs': {},
      });

      /// `fields_get` silently omits names the model doesn't define rather
      /// than raising, so presence of the key *is* the answer.
      final present = result is Map && result.containsKey('driver_employee_id');
      _hasHrFleet = present;
      return present;
    } catch (_) {
      /// Leave [_hasHrFleet] unset so the next caller retries, and report
      /// absent for now: dropping the employee columns degrades a screen,
      /// where wrongly including them fails it outright.
      return false;
    } finally {
      _probe = null;
    }
  }

  /// Records that `hr_fleet` is not installed, after a read named one of its
  /// fields as invalid — the server's own answer outranks a probe result that
  /// was wrong or carried over from another database.
  static void markHrFleetAbsent() {
    _hasHrFleet = false;
  }

  /// Forgets the probed value. Call on logout/account switch — the next
  /// session may be a different database with different modules installed.
  static void reset() {
    _hasHrFleet = null;
    _probe = null;
  }
}
