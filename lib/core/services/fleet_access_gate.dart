import 'odoo_session_manager.dart';

/// Whether the Fleet module exists on the connected server.
///
/// `ir.module.module` is only readable by `base.group_system`, so an ordinary
/// user asking it gets an AccessError that looks exactly like "not installed".
/// `fleet.vehicle` is readable by anyone who can use this app, so a successful
/// `fields_get` on it is proof enough. One retry, and any error other than a
/// genuine "model doesn't exist" counts as installed: a cold server or a
/// dropped connection must not read as a missing module.
class FleetAccessGate {
  const FleetAccessGate._();

  static Future<bool> isModuleInstalled() async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt > 0) await Future.delayed(const Duration(seconds: 1));
      try {
        final result = await OdooSessionManager.callKwWithCompany({
          'model': 'fleet.vehicle',
          'method': 'fields_get',
          'args': [
            ['id'],
            ['type'],
          ],
          'kwargs': {},
        });
        if (result is Map && result.containsKey('id')) return true;
        lastError = null;
      } catch (e) {
        lastError = e;
      }
    }
    return lastError == null ? false : !_isModuleDefinitelyMissing(lastError);
  }

  /// True only for signals that `fleet.vehicle` genuinely doesn't exist: a
  /// `KeyError` on the model name, or an explicit "not found/does not exist".
  static bool _isModuleDefinitelyMissing(Object error) {
    final raw = error.toString();
    if (RegExp(r"KeyError: '?fleet\.vehicle'?").hasMatch(raw)) return true;
    return raw.contains('fleet.vehicle') &&
        (raw.contains('not found') || raw.contains('does not exist'));
  }
}
