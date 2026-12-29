import 'odoo_session_manager.dart';

/// Per-model field availability for the connected Odoo database.
///
/// Odoo fails a `search_read`/`read`/`create`/`write` *in full* when the
/// payload names a field the model doesn't define — it raises
/// `Invalid field ... on model ...` rather than skipping the unknown name. So
/// a single field that exists in one Odoo series but not another takes down
/// the whole screen, not just the one value it feeds.
///
/// That is exactly what broke the vehicle detail and edit screens on Odoo 17:
/// `fleet.vehicle.vehicle_range` was only introduced in Odoo 18, so the detail
/// read — which asks for it unconditionally — raised on every 17 database and
/// the page rendered as "no data", even though the vehicle *list* (which never
/// asks for that field) loaded fine.
///
/// Checking `serverVersion` is not a fix for this class of bug, only a patch
/// for each instance of it:
///  * it hard-codes a cutoff that has to be revisited for every new series,
///    and a wrong guess (see `contract_date_start`, branched on `> 18` without
///    a database to confirm it against) silently breaks the newest version;
///  * it says nothing about *optional modules*. Two databases on the same
///    Odoo 17 can expose different fields depending on whether `hr_fleet` is
///    installed — which is why [FleetCapabilities] already exists — and the
///    version number cannot distinguish them.
///
/// Asking the server what it actually has answers both at once, and keeps
/// working on Odoo 19 and later without another code change.
///
/// The probe is `fields_get`, the same call [FleetCapabilities] uses and for
/// the same reason: it is readable by anyone who can read the model, where
/// `ir.model.fields` requires `base.group_system` and would raise an
/// AccessError for an ordinary fleet user — indistinguishable here from "the
/// field isn't there".
class OdooFieldSupport {
  const OdooFieldSupport._();

  /// Resolved field names per model. Populated once per model per session;
  /// deliberately in-memory only, since the answer is per-database and a
  /// stale cache would outlive an account switch or a server-side module
  /// install.
  static final Map<String, Set<String>> _cache = {};

  /// In-flight probes, so concurrent callers for the same model share one
  /// round trip instead of racing (the detail screen alone fans out several
  /// reads at once).
  static final Map<String, Future<Set<String>>> _probes = {};

  /// Every field name `model` defines on this database.
  ///
  /// Returns an empty set when the probe fails, which callers below treat as
  /// "unknown" — never as "the model has no fields".
  static Future<Set<String>> fieldsOf(String model) {
    final known = _cache[model];
    if (known != null) return Future.value(known);
    return _probes[model] ??= _probe(model);
  }

  static Future<Set<String>> _probe(String model) async {
    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': model,
        'method': 'fields_get',
        'args': [],
        'kwargs': {
          /// `fields_get` returns the full descriptor per field otherwise —
          /// help text, selection values, view metadata — which is a large
          /// response for something only the key set is wanted from.
          'attributes': ['type'],
        },
      });

      if (result is! Map) return const <String>{};
      final names = result.keys.map((e) => e.toString()).toSet();

      /// Only cache a real answer, so a probe that failed retries later
      /// instead of pinning the model to "nothing is supported".
      if (names.isNotEmpty) _cache[model] = names;
      return names;
    } catch (_) {
      return const <String>{};
    } finally {
      _probes.remove(model);
    }
  }

  /// [desired] minus whatever `model` doesn't define, order preserved.
  ///
  /// A failed probe returns [desired] untouched: dropping fields the server
  /// does have would blank out working screens, where passing a field it
  /// doesn't have fails the one call — and that call was already going to
  /// fail before this filter existed.
  static Future<List<String>> filterFields(
    String model,
    List<String> desired,
  ) async {
    final available = await fieldsOf(model);
    if (available.isEmpty) return desired;
    return desired.where(available.contains).toList();
  }

  /// [values] minus any key `model` doesn't define — the write-side twin of
  /// [filterFields], for `create`/`write` payloads.
  ///
  /// Same failure stance, and same reason.
  static Future<Map<String, dynamic>> pruneValues(
    String model,
    Map<String, dynamic> values,
  ) async {
    final available = await fieldsOf(model);
    if (available.isEmpty) return values;
    return Map<String, dynamic>.fromEntries(
      values.entries.where((e) => available.contains(e.key)),
    );
  }

  /// Whether `model` defines [field] here.
  static Future<bool> has(String model, String field) async {
    final available = await fieldsOf(model);
    if (available.isEmpty) return false;
    return available.contains(field);
  }

  /// The first name in [candidates] that `model` actually defines, or `null`
  /// if none of them do.
  ///
  /// This is how a field that was *renamed* between series should be handled —
  /// list the names newest-first and let the database pick — rather than
  /// branching on a version number that has to be guessed for releases nobody
  /// has tested against yet.
  static Future<String?> firstAvailable(
    String model,
    List<String> candidates,
  ) async {
    final available = await fieldsOf(model);
    if (available.isEmpty) return null;
    for (final candidate in candidates) {
      if (available.contains(candidate)) return candidate;
    }
    return null;
  }

  /// Runs [call] with [values], and when Odoo rejects the payload with
  /// `Invalid field 'x'`, drops that key and tries again.
  ///
  /// [pruneValues] is the first line of defence, but it can only prune what
  /// the `fields_get` probe returned — and a probe that fails comes back
  /// empty, which makes `pruneValues` a no-op. The save then dies on the very
  /// first field this series removed (`horsepower_tax` on Odoo 20), losing
  /// every other value on the form. Odoo names the offending field in its
  /// error, so the payload can heal itself instead.
  ///
  /// Only an `Invalid field` error naming a key that is actually in [values]
  /// is retried; anything else is rethrown untouched, as is the error once
  /// [maxDrops] keys have been removed.
  static Future<T> callDroppingInvalidFields<T>(
    Map<String, dynamic> values,
    Future<T> Function(Map<String, dynamic> values) call, {
    int maxDrops = 12,
  }) async {
    final payload = Map<String, dynamic>.from(values);
    for (var attempt = 0; ; attempt++) {
      try {
        return await call(payload);
      } catch (e) {
        final match = RegExp(
          r"Invalid field '([^']+)'",
        ).firstMatch(e.toString());
        final field = match?.group(1);
        if (field == null ||
            !payload.containsKey(field) ||
            attempt >= maxDrops) {
          rethrow;
        }
        payload.remove(field);
      }
    }
  }

  /// Forgets every probed model. Call on logout/account switch — the next
  /// session may be a different database, or a different Odoo series.
  static void reset() {
    _cache.clear();
    _probes.clear();
  }
}
