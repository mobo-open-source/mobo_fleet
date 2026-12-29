import 'dart:async';

import 'package:odoo_rpc/odoo_rpc.dart';

/// The connected Odoo database's subscription/trial has expired. Odoo's own
/// server already refuses to authenticate once a database is truly expired,
/// raising this exact text as the login error -- this type lets callers
/// tell that apart from a plain wrong-password/wrong-database-name
/// rejection, which otherwise collapsed into the same generic
/// "check your credentials" message.
///
/// A plain [Exception] (not an `AppException`): `AppException.toString()`
/// prefixes the type name, and this text is shown to the user verbatim.
class DatabaseExpiredException implements Exception {
  const DatabaseExpiredException();

  static const String message =
      'This database has expired. Please contact your administrator or '
      'Odoo to renew the subscription.';

  @override
  String toString() => message;
}

/// Decides whether the Odoo database behind a session has expired.
///
/// Odoo Enterprise's `web_enterprise` module adds `expiration_date` to the
/// session info (`/web/session/get_session_info`) of internal users;
/// Community never sends it, so Community is never "expired". The server only
/// reveals it to an authenticated user, so this runs right after the password
/// (or OTP) is accepted, never when the database is picked.
///
/// Every failure to read the date is treated as "not expired": a user is only
/// ever turned away on a definite answer.
class DatabaseExpiry {
  const DatabaseExpiry._();

  /// Whether an error message (an [OdooException.message] or a raw
  /// `e.toString()`) is Odoo's own "database expired" rejection rather than
  /// a wrong password or wrong database name.
  static bool looksLikeExpiryError(String message) {
    final m = message.toLowerCase();
    return m.contains('database has expired') ||
        m.contains('renew the subscription');
  }

  static final RegExp _datePattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}):(\d{2}))?',
  );

  /// Whether a raw `expiration_date` value (`YYYY-MM-DD`, optionally with
  /// `HH:MM:SS`, UTC) is already due.
  ///
  /// The rule is the Odoo web client's: `Math.round(daysLeft) <= 0`, where
  /// `daysLeft` is the time left in days -- so less than 12 hours left counts
  /// as expired, exactly 12 hours does not. Anything that is not a well-formed
  /// date string (null, `false`, empty, garbage, an impossible calendar date)
  /// is not expired.
  static bool hasExpired(Object? value, {DateTime? now}) {
    if (value is! String) return false;

    final match = _datePattern.firstMatch(value.trim());
    if (match == null) return false;

    final parts = [
      for (var i = 1; i <= 6; i++) int.tryParse(match.group(i) ?? '') ?? 0,
    ];
    final expiry = DateTime.utc(
      parts[0],
      parts[1],
      parts[2],
      parts[3],
      parts[4],
      parts[5],
    );

    /// `DateTime.utc` rolls impossible dates over (month 13, Feb 30) instead
    /// of rejecting them, so read the components back.
    if (expiry.year != parts[0] ||
        expiry.month != parts[1] ||
        expiry.day != parts[2] ||
        expiry.hour != parts[3] ||
        expiry.minute != parts[4] ||
        expiry.second != parts[5]) {
      return false;
    }

    final daysLeft =
        expiry.difference((now ?? DateTime.now()).toUtc()).inSeconds / 86400;
    return daysLeft.round() <= 0;
  }

  /// The testable core. Reads `expiration_date` from the session info and
  /// falls back to the `database.expiration_date` config parameter only when
  /// the session-info call itself threw. A map without the key (Community),
  /// a `false` value or a non-map answer is an answer: not expired, and the
  /// parameter is not read. Any error is "not expired".
  static Future<bool> check({
    required Future<dynamic> Function() readSessionInfo,
    required Future<dynamic> Function() readParameter,
  }) async {
    dynamic info;
    try {
      info = await readSessionInfo();
    } catch (_) {
      try {
        return hasExpired(await readParameter());
      } catch (_) {
        return false;
      }
    }

    if (info is! Map) return false;
    return hasExpired(info['expiration_date']);
  }

  /// [check] over an authenticated [client]. Calls the client directly rather
  /// than through the session manager's wrappers, which retry an
  /// auth-looking failure with a password login.
  static Future<bool> isExpired(OdooClient client) {
    return check(
      readSessionInfo: () =>
          client.callRPC('/web/session/get_session_info', 'call', {}),
      readParameter: () => client.callKw({
        'model': 'ir.config_parameter',
        'method': 'get_param',
        'args': ['database.expiration_date'],
        'kwargs': {},
      }),
    ).timeout(const Duration(seconds: 10), onTimeout: () => false);
  }
}
