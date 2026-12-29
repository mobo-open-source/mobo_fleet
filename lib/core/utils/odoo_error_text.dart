import 'package:odoo_rpc/odoo_rpc.dart';

import '../services/connectivity_service.dart';

/// Turns whatever a failed Odoo call threw into one short sentence a person
/// can act on.
///
/// Odoo wraps its message in a JSON-RPC envelope that stringifies as
/// `{code: 0, message: Odoo Server Error, data: {name: ...ValidationError,
/// message: The operation cannot be completed: The license plate must be
/// unique !, arguments: [...], debug: Traceback ...}}`. Only the inner
/// `data.message` is meant for the user; the rest is noise.
class OdooErrorText {
  const OdooErrorText._();

  /// Friendly, ready-to-show message for [error].
  static String message(Object error) {
    if (error is NoInternetException) {
      return 'No internet connection. Check your Wi‑Fi or mobile data and try again.';
    }
    if (error is ServerUnreachableException) {
      return 'Cannot reach the server. Check your connection and try again.';
    }

    final raw = error is OdooException ? error.message : error.toString();
    final text = _inner(raw);
    final lower = text.toLowerCase();

    if (lower.contains('license plate') && lower.contains('unique')) {
      return 'This license plate is already used by another vehicle. '
          'Please enter a different one.';
    }
    if (lower.contains('access denied') ||
        lower.contains('accesserror') ||
        lower.contains('not allowed to') ||
        lower.contains('you do not have')) {
      return 'You don\'t have permission to do this. '
          'Please contact your administrator.';
    }
    if (lower.contains('session expired') ||
        lower.contains('sessionexpired') ||
        lower.contains('session_expired')) {
      return 'Your session has expired. Please sign in again.';
    }
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection refused') ||
        lower.contains('timeoutexception')) {
      return 'Cannot reach the server. Check your connection and try again.';
    }
    if (lower.startsWith('invalid field')) {
      return 'Your Odoo server doesn\'t support one of the fields in this form. '
          'Please update the app or contact your administrator.';
    }
    if (text.isEmpty) return 'Something went wrong. Please try again.';

    return _sentence(text);
  }

  /// The user-facing part of Odoo's error, or the raw text when the shape is
  /// not the usual envelope.
  static String _inner(String raw) {
    var text = raw;

    final envelope = RegExp(
      r'data:\s*\{\s*name:[^,]*,\s*message:\s*(.*?)\s*(?:,\s*arguments:|,\s*context:|,\s*debug:|\}\s*\}?\s*$)',
      dotAll: true,
    ).firstMatch(raw);
    if (envelope != null) {
      text = envelope.group(1) ?? raw;
    } else {
      final plain = RegExp(
        r'message:\s*(.*?)\s*(?:,\s*data:|$)',
        dotAll: true,
      ).firstMatch(raw);
      if (plain != null) text = plain.group(1) ?? raw;
    }

    return text
        .replaceAll(RegExp(r'^\s*(OdooException|Exception):\s*'), '')
        .replaceAll(RegExp(r'^The operation cannot be completed:\s*'), '')
        .replaceAll(RegExp(r'\s*!\s*$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _sentence(String text) {
    var out = text.length > 300 ? '${text.substring(0, 300)}…' : text;
    out = out[0].toUpperCase() + out.substring(1);
    return RegExp(r'[.!?…]$').hasMatch(out) ? out : '$out.';
  }
}
