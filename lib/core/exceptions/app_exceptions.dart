/// Centralized application exceptions for consistent error handling.
abstract class AppException implements Exception {
  final String message;
  final String? code;
  final Object? cause;
  AppException(this.message, {this.code, this.cause});
  @override
  String toString() => '$runtimeType: $message';
}

/// The sign-in or the session was refused.
class AuthException extends AppException {
  AuthException(super.message, {super.code, super.cause});
}

/// The user switched accounts, or signed out, while a request was running. Its
/// answer belongs to the previous account and is dropped.
class AccountChangedException extends AppException {
  AccountChangedException() : super('The account was changed.');
}

/// Raised when credentials authenticate correctly but belong to a *portal*
/// (share) user rather than an internal one.
///
/// Odoo happily issues a session to a portal user — the password is right, so
/// nothing about the login itself fails. Every fleet model then refuses them
/// at the access-rights layer, which would otherwise surface as a stream of
/// unexplained empty screens deep inside the app. Rejecting at the credentials
/// screen is both clearer and cheaper.
///
/// Deliberately an [AuthException]: it is a reason the sign-in cannot stand,
/// and any generic `catch` that already handles auth failures should keep
/// treating it as one.
class PortalUserException extends AuthException {
  PortalUserException([String? message]) : super(message ?? portalUserMessage);

  /// Single source of truth for the wording, so the inline error under the
  /// password field and the dialog above it cannot drift apart.
  static const String portalUserMessage =
      'Portal users cannot use this app. '
      'Please log in with an internal user account.';
}

/// The entered values were not accepted.
class ValidationException extends AppException {
  ValidationException(super.message, {super.code, super.cause});
}
