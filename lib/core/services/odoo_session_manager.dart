import 'package:mobo_projects/core/utils/odoo_binary_normalizer.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:mobo_projects/features/login/providers/login_provider.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../exceptions/app_exceptions.dart';
import '../models/appsession.dart';
import 'secure_storage_service.dart';
import 'connectivity_service.dart';
import 'database_expiry_service.dart';

/// Whether [error] is Odoo's two-factor (TOTP) challenge rather than a genuine
/// authentication failure.
///
/// `odoo_rpc` cannot deserialise the response Odoo returns for a TOTP-protected
/// account, so the challenge surfaces as a Dart type error mentioning
/// `type 'null'` and `Map<String, ...>`. HTML bodies, 502s and timeouts are
/// excluded so a server fault is never mistaken for a 2FA prompt.
///
/// Every site that routes into `TotpPage` must use this one predicate — the
/// rule is a heuristic over an error string, so duplicated copies drift apart.
bool isTwoFactorChallenge(Object error) {
  final msg = error.toString().toLowerCase();
  return msg.contains("type 'null'") &&
      msg.contains('map<string') &&
      !msg.contains('html') &&
      !msg.contains('502') &&
      !msg.contains('timeout');
}

class OdooSessionManager {
  /// Session state
  static OdooClient? _client;
  static AppSessionData? _cachedSession;
  static bool _isRefreshing = false;
  static DateTime? _lastAuthTime;

  /// Retry configuration
  static const int _maxRetries = 3;
  static const Duration _baseDelay = Duration(milliseconds: 500);
  static const Duration _sessionCacheValidDuration = Duration(minutes: 5);

  /// Callbacks for session events
  static Function(AppSessionData)? _onSessionUpdated;
  static Function()? _onSessionCleared;

  /// Set callbacks for session lifecycle events
  static void setSessionCallbacks({
    Function(AppSessionData)? onSessionUpdated,
    Function()? onSessionCleared,
  }) {
    _onSessionUpdated = onSessionUpdated;
    _onSessionCleared = onSessionCleared;
  }

  /// Check if an error is retryable
  static bool _isRetryableError(Object e) {
    if (e is SocketException) return true;
    if (e is TimeoutException) return true;
    if (e is http.ClientException) return true;

    final errorStr = e.toString().toLowerCase();
    return errorStr.contains('connection reset') ||
        errorStr.contains('timed out') ||
        errorStr.contains('connection refused');
  }

  /// Restore a previously saved session and force a company context
  static Future<bool> restoreSession({required int companyId}) async {
    if (companyId <= 0) return false;

    final saved = await getCurrentSession();
    if (saved == null) return false;

    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(saved.serverUrl);

      /// Create client using stored session ID (no invalid casts)
      final OdooClient client = OdooClient(
        saved.serverUrl,
        sessionId: saved.odooSession,
      );

      /// Ensure allowed companies include the requested one
      List<int> allowed = [...saved.allowedCompanyIds];

      /// If the allowed list is empty, we might need to fetch defaults.
      /// But if it's populated, we trust the user's selection and just ensure the active company is added.
      if (allowed.isEmpty && saved.userId != 0) {
        try {
          final userCompanies = await _fetchUserCompanies(client, saved.userId);
          final loadedAllowed =
              (userCompanies['company_ids'] as List<int>? ?? []);
          if (loadedAllowed.isNotEmpty) allowed = loadedAllowed;
        } catch (e) {}
      }

      final refreshed = saved.copyWith(
        expiresAt: DateTime.now().add(const Duration(hours: 24)),
        selectedCompanyId: companyId,

        /// Target company first — see [orderedAllowedCompanyIds].
        allowedCompanyIds: orderedAllowedCompanyIds(companyId, allowed),
        isStockUser: saved.isStockUser,
      );

      _client = client;
      _cachedSession = refreshed;
      _lastAuthTime = DateTime.now();
      await refreshed.saveToPrefs();
      ConnectivityService.instance.setCurrentServerUrl(refreshed.serverUrl);
      _onSessionUpdated?.call(refreshed);
      return true;
    } on NoInternetException catch (_) {
      return false;
    } on ServerUnreachableException catch (_) {
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Check if an error is authentication-related
  static bool _isAuthError(Object e) {
    final errorStr = e.toString().toLowerCase();
    return errorStr.contains('401') ||
        errorStr.contains('unauthorized') ||
        errorStr.contains('access denied') ||
        errorStr.contains('invalid session') ||
        errorStr.contains('session expired') ||
        errorStr.contains('authentication') ||
        errorStr.contains('forbidden') ||
        errorStr.contains('403');
  }

  /// Get current session from cache or storage
  static Future<AppSessionData?> getCurrentSession() async {
    if (_cachedSession != null) return _cachedSession;

    /// Try to restore from preferences
    try {
      final saved = await AppSessionData.fromPrefs();
      if (saved == null) return null;

      if (saved.odooSession.id.isNotEmpty) {
        final session = AppSessionData(
          odooSession: saved.odooSession,
          password: saved.password,
          serverUrl: saved.serverUrl,
          database: saved.database,
        );
        return session;
      }

      /// Re-authenticate to get fresh session
      final client = OdooClient(saved.serverUrl);
      final odooSession = await client.authenticate(
        saved.database,
        saved.userLogin,
        saved.password,
      );

      final sessionData = AppSessionData(
        odooSession: odooSession,
        password: saved.password,
        serverUrl: saved.serverUrl,
        database: saved.database,
        expiresAt: DateTime.now().add(const Duration(hours: 24)),
        selectedCompanyId: saved.selectedCompanyId,
        allowedCompanyIds: saved.allowedCompanyIds,
        isStockUser: saved.isStockUser,
      );

      _client = client;
      _cachedSession = sessionData;
      _lastAuthTime = DateTime.now();
      ConnectivityService.instance.setCurrentServerUrl(saved.serverUrl);

      return sessionData;
    } catch (e) {
      return null;
    }
  }

  /// Check if current session is valid (not expired)
  static Future<bool> isSessionValid() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('isLoggedIn') ?? false;
  }

  static int _parseMajorVersionStatic(String serverVersion) {
    final match = RegExp(r'\d+').firstMatch(serverVersion);
    if (match != null) return int.tryParse(match.group(0)!) ?? 0;
    return 0;
  }

  /// The connected server's major Odoo version (17, 18, 19, ...), parsed
  /// from the active session's `server_version`. Returns 0 when there's no
  /// active session or the version string can't be parsed — callers should
  /// treat that as "unknown", not as a specific version.
  static Future<int> getServerMajorVersion() async {
    final session = await getCurrentSession();
    final version = session?.odooSession.serverVersion;
    if (version == null || version.isEmpty) return 0;
    return _parseMajorVersionStatic(version);
  }

  /// Odoo 20 split `fleet.vehicle.log.services.date` into `date_from`/
  /// `date_to` (a start/end pair) — the plain `date` field no longer exists
  /// on that model, so every read/write/domain filter against it has to use
  /// whichever name the connected server actually has, or it 500s with
  /// "Invalid field 'date'". An unknown version (0) falls back to `date`,
  /// matching every version actually supported before this split (17-19).
  static Future<String> fleetServiceDateField() async {
    final major = await getServerMajorVersion();
    return major >= 20 ? 'date_from' : 'date';
  }

  /// Whether a `res.users.read(['share'])` response describes a portal user.
  ///
  /// Only an explicit `share == true` counts. Anything else — an empty list,
  /// a record without the key, a `null`, a shape that isn't what was asked
  /// for — reads as internal, matching the fail-open stance in
  /// [_assertInternalUser]: a malformed metadata response must never be what
  /// locks a legitimate user out of the app.
  @visibleForTesting
  static bool isPortalUserRead(dynamic readResult) {
    if (readResult is! List || readResult.isEmpty) return false;
    final record = readResult.first;
    if (record is! Map) return false;
    return record['share'] == true;
  }

  /// Whether a raw `session_info` payload describes a portal user.
  ///
  /// Odoo has reported `is_internal_user` in `session_info` since v16, so the
  /// 2FA path can decide without a further request. Only an explicit `false`
  /// rejects: a server that omits the key is read as internal, for the same
  /// reason [isPortalUserRead] is lenient.
  @visibleForTesting
  static bool isPortalSessionInfo(Map<String, dynamic> sessionInfo) =>
      sessionInfo['is_internal_user'] == false;

  /// Rejects a session that belongs to a portal (share) user.
  ///
  /// Called on every path that establishes a session, *before* anything is
  /// persisted, so a rejected login leaves no saved account, no `isLoggedIn`
  /// flag and no cached session behind — the user simply stays on the
  /// credentials screen.
  ///
  /// Detection reads `res.users.share`, which Odoo computes as "not a member
  /// of `base.group_user`" and stores on the user record. It is listed in
  /// `SELF_READABLE_FIELDS` in every supported series, so a portal user is
  /// allowed to read it about themselves — the one field of this check that
  /// had to be confirmed, since the whole point is to run it *as* the user
  /// being rejected.
  ///
  /// A read that fails for any other reason is treated as "internal": locking
  /// a legitimate user out of the app because a metadata call hiccuped is a
  /// far worse failure than letting a portal user reach the access-denied
  /// screens they would have hit before this check existed.
  static Future<void> _assertInternalUser(OdooClient client, int userId) async {
    bool isPortalUser = false;

    try {
      final result = await client.callKw({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [userId],
          ['share'],
        ],
        'kwargs': const {},
      });

      isPortalUser = isPortalUserRead(result);
    } catch (_) {
      return;
    }

    if (!isPortalUser) return;

    /// Hand the session back to the server rather than abandoning the cookie,
    /// so the rejected login doesn't leave a live session sitting on the
    /// Odoo side.
    try {
      await client.destroySession();
    } catch (_) {}

    throw PortalUserException();
  }

  /// Refuses a login to a database whose subscription has expired, handing
  /// the just-created session back to the server so no live session is left
  /// behind. Best effort: reading the expiry date is admin-only on many
  /// installs, in which case this passes and Odoo's own rejection of a truly
  /// expired database (see `looksLikeExpiryError`) is still what stops it.
  static Future<void> _assertDatabaseNotExpired(OdooClient client) async {
    if (!await DatabaseExpiryService.isExpired(client: client)) return;
    try {
      await client.destroySession();
    } catch (_) {}
    throw const DatabaseExpiredException();
  }

  static Future<LoginStatus> loginAndSaveSession({
    required String serverUrl,
    required String database,
    required String userLogin,
    required String password,
    bool autoLoadCompanies = true,
    bool otp = false,
    OdooClient? odooClient,
    String? sessionId,
  }) async {
    /// Validate inputs
    if (serverUrl.isEmpty || database.isEmpty || userLogin.isEmpty) {
      throw Exception('Invalid login parameters');
    }

    /// Normalize server URL
    String normalizedUrl = serverUrl.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = 'https://$normalizedUrl';
    }

    /// Connectivity checks
    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(normalizedUrl);
    } catch (e) {
      rethrow;
    }

    OdooClient client;
    if (!otp) {
      client = OdooClient(normalizedUrl);
    } else {
      client = odooClient!;
    }

    /// Retry authentication on transient failures
    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        OdooSession odooSession;
        if (!otp) {
          odooSession = await client.authenticate(
            database,
            userLogin,
            password,
          );
        } else {
          odooSession = client.sessionId!;
        }

        /// 1st: database expiry. Nothing else about this login matters if
        /// the database can no longer be used, so it is decided before the
        /// account-type check below and before anything is persisted.
        await _assertDatabaseNotExpired(client);

        /// 2nd: before companies, before prefs, before the cached session —
        /// a portal user must not leave any trace of a login behind.
        await _assertInternalUser(client, odooSession.userId);

        int? selectedCompanyId;
        List<int> allowedCompanyIds = [];

        if (autoLoadCompanies) {
          try {
            final userInfo = await _fetchUserCompanies(
              client,
              odooSession.userId,
            );

            final fetchedAllowed =
                (userInfo['company_ids'] as List?)?.cast<int>() ?? [];

            /// The user's own `company_id` is the active one, exactly as the
            /// web client would open it. Left null when the server didn't
            /// report one, so Odoo falls back to `user.company_id` instead of
            /// this app guessing a company id and filing records under it.
            selectedCompanyId = userInfo['company_id'] as int?;
            allowedCompanyIds = orderedAllowedCompanyIds(
              selectedCompanyId,
              fetchedAllowed,
            );
          } catch (e) {}
        }

        /// Check for stock user group
        bool isStockUser = false;

        final sessionData = AppSessionData(
          odooSession: odooSession,
          password: password,
          serverUrl: normalizedUrl,
          database: database,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
          selectedCompanyId: selectedCompanyId,

          /// will be 1 in your forced case
          allowedCompanyIds: allowedCompanyIds,

          /// will contain 1
          isStockUser: isStockUser,
        );

        await sessionData.saveToPrefs();

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('lastServerUrl', normalizedUrl);
        await prefs.setString('lastDatabase', database);

        _client = client;
        _cachedSession = sessionData;
        _lastAuthTime = DateTime.now();

        ConnectivityService.instance.setCurrentServerUrl(normalizedUrl);
        _onSessionUpdated?.call(sessionData);

        return LoginStatus.success;
      } catch (e) {
        /// Not a login failure to retry or report as bad credentials — the
        /// password was correct, the account is simply the wrong kind. Must
        /// be rethrown ahead of every other branch, or the generic handling
        /// below would flatten it into `LoginStatus.failed` and the user
        /// would be told their credentials were wrong.
        if (e is PortalUserException) rethrow;

        /// Expired database: a verdict, not a failure to retry.
        if (e is DatabaseExpiredException) return LoginStatus.databaseExpired;

        /// Handle HTML response error
        if (e is FormatException && e.toString().contains('<html>')) {
          throw Exception(
            'Server returned HTML instead of JSON. Please check server URL and ensure Odoo is running.',
          );
        }

        if (isTwoFactorChallenge(e)) {
          return LoginStatus.twoFactorEnabled;
        }

        /// Checked before the generic credential-error branch below, since
        /// Odoo's own "database has expired" rejection would otherwise be
        /// swallowed by it (or by the catch-all `LoginStatus.failed` at the
        /// bottom) and show as a plain wrong-credentials/wrong-database
        /// message instead of the real reason.
        if (DatabaseExpiryService.looksLikeExpiryError(e.toString())) {
          return LoginStatus.databaseExpired;
        }

        /// Don't retry credential errors
        if (e.toString().toLowerCase().contains('access denied') ||
            e.toString().toLowerCase().contains('wrong login/password') ||
            e.toString().toLowerCase().contains('invalid database')) {
          return LoginStatus.failed;
        }

        /// Retry on connection errors
        if (attempt < _maxRetries && _isRetryableError(e)) {
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        /// Non-retryable error or exhausted retries
        if (e is NoInternetException || e is ServerUnreachableException) {
          rethrow;
        }
        return LoginStatus.failed;
      }
    }

    return LoginStatus.failed;
  }

  /// Fetch user's company information from Odoo
  static Future<Map<String, dynamic>> _fetchUserCompanies(
    OdooClient client,
    int userId,
  ) async {
    try {
      final result = await client.callKw({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [userId],
          ['company_id', 'company_ids'],
        ],
        'kwargs': {},
      });

      if (result is List && result.isNotEmpty) {
        final userData = result[0];

        /// Extract company_id (can be int or [id, name])
        int? companyId;
        if (userData['company_id'] is int) {
          companyId = userData['company_id'];
        } else if (userData['company_id'] is List &&
            userData['company_id'].isNotEmpty) {
          companyId = userData['company_id'][0];
        }

        /// Extract company_ids
        List<int> companyIds = [];
        if (userData['company_ids'] is List) {
          companyIds = (userData['company_ids'] as List)
              .map((e) => e is int ? e : null)
              .whereType<int>()
              .toList();
        }

        return {'company_id': companyId, 'company_ids': companyIds};
      }

      return {};
    } catch (e) {
      return {};
    }
  }

  /// Reads `/web/session/get_session_info` with [sessionId] replayed as the
  /// session cookie.
  ///
  /// Returns null whenever the server does not answer with a signed-in
  /// payload — a logged-out or expired session still replies `200` with a
  /// null `uid`, so the status code alone says nothing.
  static Future<Map<String, dynamic>?> fetchSessionInfo({
    required String serverUrl,
    required String sessionId,
  }) async {
    if (sessionId.isEmpty) return null;

    try {
      final response = await http
          .post(
            Uri.parse('$serverUrl/web/session/get_session_info'),
            headers: {
              HttpHeaders.cookieHeader: 'session_id=$sessionId',
              HttpHeaders.contentTypeHeader: 'application/json',
            },
            body: jsonEncode({
              'jsonrpc': '2.0',
              'method': 'call',
              'params': <String, dynamic>{},
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;

      final result = decoded['result'];
      if (result is! Map) return null;

      final info = Map<String, dynamic>.from(result);
      return info['uid'] is int ? info : null;
    } catch (e) {
      return null;
    }
  }

  /// Re-adopts the Odoo session an account already holds, instead of logging
  /// in again with its password.
  ///
  /// Odoo trusts the *session* that cleared a two-factor challenge, not the
  /// credentials behind it: a fresh RPC `authenticate` on a 2FA account always
  /// raises the TOTP challenge again, no matter how recently the user passed
  /// it. Replaying the stored session cookie is therefore what lets a switch
  /// back into such an account stay silent — the same reasoning
  /// `TotpPage._finalizeLogin` follows for a device Odoo already trusts.
  ///
  /// Returns null when there is no session to adopt — none stored, expired or
  /// revoked server-side, or resolving to a different user or database — so
  /// the caller can fall back to a password login (and, for a 2FA account,
  /// to the challenge that genuinely is required again).
  static Future<AppSessionData?> resumeStoredSession({
    required String serverUrl,
    required String database,
    required String? sessionId,
    required String password,
    int? expectedUserId,
  }) async {
    if (sessionId == null || sessionId.isEmpty) return null;
    if (serverUrl.isEmpty || database.isEmpty) return null;

    /// Normalize server URL
    String normalizedUrl = serverUrl.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = 'https://$normalizedUrl';
    }

    await ConnectivityService.instance.ensureInternetOrThrow();
    await ConnectivityService.instance.ensureServerReachable(normalizedUrl);

    final info = await fetchSessionInfo(
      serverUrl: normalizedUrl,
      sessionId: sessionId,
    );
    if (info == null) return null;

    /// The cookie has to still belong to the account being switched into, on
    /// the database it was stored against. A session id that resolves to
    /// anyone else is treated as no session at all rather than silently
    /// signing the user in as the wrong person.
    if (expectedUserId != null && info['uid'] != expectedUserId) return null;
    final sessionDb = info['db'];
    if (sessionDb is String && sessionDb.isNotEmpty && sessionDb != database) {
      return null;
    }

    /// Same gate every other session-establishing path applies, before
    /// anything is cached or persisted.
    if (isPortalSessionInfo(info)) throw PortalUserException();

    final OdooSession odooSession;
    try {
      /// `get_session_info` carries no `id`, so the cookie supplies it.
      odooSession = OdooSession.fromSessionInfo(
        info,
      ).updateSessionId(sessionId);
    } catch (e) {
      /// A payload this build can't read is indistinguishable from no
      /// session — fall back to the password login rather than guessing.
      return null;
    }

    final allowed = odooSession.allowedCompanies.map((c) => c.id).toList();
    final sessionData = AppSessionData(
      odooSession: odooSession,
      password: password,
      serverUrl: normalizedUrl,
      database: database,
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
      selectedCompanyId: odooSession.companyId > 0
          ? odooSession.companyId
          : null,
      allowedCompanyIds: orderedAllowedCompanyIds(
        odooSession.companyId > 0 ? odooSession.companyId : null,
        allowed,
      ),
    );

    /// Adopt the cookie-backed client directly: building one from credentials
    /// here would re-introduce the very login this method exists to avoid.
    _client = OdooClient(normalizedUrl, sessionId: odooSession);
    _cachedSession = sessionData;
    _lastAuthTime = DateTime.now();
    ConnectivityService.instance.setCurrentServerUrl(normalizedUrl);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastServerUrl', normalizedUrl);
    await prefs.setString('lastDatabase', database);

    return sessionData;
  }

  /// Authenticate without saving (for account switching)
  static Future<AppSessionData?> authenticate({
    required String serverUrl,
    required String database,
    required String username,
    required String password,
  }) async {
    if (serverUrl.isEmpty || database.isEmpty || username.isEmpty) {
      throw Exception('Invalid authentication parameters');
    }

    if (password.isEmpty) {
      throw Exception('Empty password - account needs re-authentication');
    }

    /// Normalize server URL
    String normalizedUrl = serverUrl.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = 'https://$normalizedUrl';
    }

    await ConnectivityService.instance.ensureInternetOrThrow();
    await ConnectivityService.instance.ensureServerReachable(normalizedUrl);

    final client = OdooClient(normalizedUrl);

    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        final odooSession = await client.authenticate(
          database,
          username,
          password,
        );

        /// Same gates, in the same order, as [loginAndSaveSession]: expiry
        /// first, then account type.
        await _assertDatabaseNotExpired(client);
        await _assertInternalUser(client, odooSession.userId);

        final sessionData = AppSessionData(
          odooSession: odooSession,
          password: password,
          serverUrl: normalizedUrl,
          database: database,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
        );

        _cachedSession = sessionData;
        ConnectivityService.instance.setCurrentServerUrl(normalizedUrl);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('lastServerUrl', normalizedUrl);
        await prefs.setString('lastDatabase', database);
        return sessionData;
      } catch (e) {
        /// See [loginAndSaveSession]: a portal user is a verdict, not a
        /// transient failure, so it must not be retried or reshaped.
        if (e is PortalUserException || e is DatabaseExpiredException) rethrow;

        if (e is FormatException && e.toString().contains('<html>')) {
          throw Exception(
            'Server returned HTML instead of JSON. Please check server URL.',
          );
        }

        if (e.toString().toLowerCase().contains('access denied') ||
            e.toString().toLowerCase().contains('wrong login/password')) {
          throw e;
        }

        if (attempt < _maxRetries && _isRetryableError(e)) {
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        throw e;
      }
    }

    throw Exception('Authentication failed after $_maxRetries attempts');
  }

  /// Update current session (for account switching)
  static Future<void> updateSession(AppSessionData newSession) async {
    _cachedSession = newSession;
    await newSession.saveToPrefs();

    /// Clear client to force re-authentication
    _client = null;
    _lastAuthTime = null;

    ConnectivityService.instance.setCurrentServerUrl(newSession.serverUrl);
    _onSessionUpdated?.call(newSession);
  }

  /// Refresh expired session by re-authenticating
  static Future<bool> refreshSession() async {
    /// Prevent concurrent refresh attempts
    if (_isRefreshing) {
      await Future.delayed(const Duration(milliseconds: 500));
      return await isSessionValid();
    }

    _isRefreshing = true;
    try {
      final session = await getCurrentSession();

      if (session == null) {
        throw StateError('No Odoo session available. Please login.');
      }

      try {
        await ConnectivityService.instance.ensureInternetOrThrow();
        await ConnectivityService.instance.ensureServerReachable(
          session.serverUrl,
        );

        /// A session that is only expired *locally* (the 24h stamp lapsed)
        /// may well still be live on the server. Ask before re-authenticating:
        /// for a two-factor account a password login raises the TOTP
        /// challenge, so an expiry stamp alone must never be what drags the
        /// user back through it.
        final info = await fetchSessionInfo(
          serverUrl: session.serverUrl,
          sessionId: session.odooSession.id,
        );
        if (info != null && info['uid'] == session.userId) {
          final revived = session.copyWith(
            expiresAt: DateTime.now().add(const Duration(hours: 24)),
          );

          _client = OdooClient(
            session.serverUrl,
            sessionId: session.odooSession,
          );
          _cachedSession = revived;
          _lastAuthTime = DateTime.now();
          await revived.saveToPrefs();
          _onSessionUpdated?.call(revived);

          ConnectivityService.instance.setCurrentServerUrl(revived.serverUrl);
          return true;
        }

        final client = OdooClient(session.serverUrl);
        final newOdooSession = await client.authenticate(
          session.database,
          session.userLogin,
          session.password,
        );

        _client = client;

        final refreshedSession = session.copyWith(
          odooSession: newOdooSession,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
        );

        _cachedSession = refreshedSession;
        _lastAuthTime = DateTime.now();
        await refreshedSession.saveToPrefs();
        _onSessionUpdated?.call(refreshedSession);

        ConnectivityService.instance.setCurrentServerUrl(
          refreshedSession.serverUrl,
        );

        return true;
      } on NoInternetException catch (e) {
        return false;
      } on ServerUnreachableException catch (e) {
        return false;
      }
    } finally {
      _isRefreshing = false;
    }
  }

  /// Get authenticated client (nullable version)
  static Future<OdooClient?> getClient() async {
    try {
      return await getClientEnsured();
    } catch (e) {
      return null;
    }
  }

  /// Get authenticated client (throws on error)
  /// Reuses existing client when valid, only re-authenticates when necessary
  static Future<OdooClient> getClientEnsured() async {
    final session = await getCurrentSession();
    if (session == null) {
      throw StateError('No Odoo session available. Please login.');
    }

    /// Check if session is expired
    if (session.isExpired) {
      final refreshed = await refreshSession();
      if (!refreshed) {
        if (_client == null) {
          _client = OdooClient(session.serverUrl);
        }
        return _client!;
      }
    }

    /// Reuse existing client if valid
    if (_client != null &&
        _lastAuthTime != null &&
        DateTime.now().difference(_lastAuthTime!) <
            _sessionCacheValidDuration) {
      return _client!;
    }

    /// Create new authenticated client
    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(
        session.serverUrl,
      );

      OdooClient client;
      final saved = await AppSessionData.fromPrefs();
      if (saved != null) {
        client = OdooClient(session.serverUrl, sessionId: session.odooSession);
      } else {
        client = OdooClient(session.serverUrl);

        /// Retry authentication on transient failures
        for (int attempt = 1; attempt <= _maxRetries; attempt++) {
          try {
            await client.authenticate(
              session.database,
              session.userLogin,
              session.password,
            );
            break;
          } catch (e) {
            if (attempt >= _maxRetries || !_isRetryableError(e)) rethrow;
            final delay = _baseDelay * attempt;
            await Future.delayed(delay);
          }
        }
      }

      _client = client;
      _lastAuthTime = DateTime.now();

      /// Update session expiry
      final updatedSession = session.copyWith(
        expiresAt: DateTime.now().add(const Duration(hours: 24)),
      );
      _cachedSession = updatedSession;
      await updatedSession.saveToPrefs();
      return client;
    } on NoInternetException catch (e) {
      final client = OdooClient(session.serverUrl);
      _client = client;
      return client;
    } on ServerUnreachableException catch (e) {
      final client = OdooClient(session.serverUrl);
      _client = client;
      return client;
    }
  }

  /// Execute action with auto session refresh on auth errors
  static Future<T> callWithSession<T>(
    Future<T> Function(OdooClient client) action,
  ) async {
    final client = await getClientEnsured();

    try {
      return OdooBinaryNormalizer.normalize(await action(client)) as T;
    } catch (e) {
      /// Don't retry on connectivity issues
      if (e is NoInternetException || e is ServerUnreachableException) {
        rethrow;
      }

      /// Retry once on auth errors
      if (_isAuthError(e)) {
        final refreshed = await refreshSession();
        if (refreshed) {
          final newClient = await getClientEnsured();
          return OdooBinaryNormalizer.normalize(await action(newClient)) as T;
        } else {}
      }

      rethrow;
    }
  }

  /// Safe wrapper for callKw with automatic company context injection
  /// This is the recommended method for all RPC calls to ensure proper multi-company support
  static Future<dynamic> safeCallKw(Map<String, dynamic> payload) {
    return callKwWithCompany(payload);
  }

  /// Safe wrapper for callKw WITHOUT company context injection
  /// Use this only for system-level calls that should not be company-filtered
  /// (e.g., fetching company list, user authentication, etc.)
  static Future<dynamic> safeCallKwWithoutCompany(
    Map<String, dynamic> payload,
  ) {
    return callWithSession((client) => client.callKw(payload));
  }

  /// Safe wrapper for callRPC
  static Future<dynamic> safeCallRPC(
    String path,
    String method,
    Map<String, dynamic> args,
  ) {
    return callWithSession((client) => client.callRPC(path, method, args));
  }

  /// Fetch the list of allowed companies (id, name) for the current user.
  /// This performs:
  /// 1) Read user's company_ids
  /// 2) search_read on res.company for id, name
  static Future<List<Map<String, dynamic>>> getAllowedCompaniesList() async {
    final client = await getClientEnsured();
    final session = await getCurrentSession();
    if (session == null) return [];

    final info = await _fetchUserCompanies(client, session.userId);
    final ids = (info['company_ids'] as List<int>? ?? []);
    if (ids.isEmpty) return [];

    /// Use safeCallKwWithoutCompany since we're fetching company list itself
    final companiesRes = await safeCallKwWithoutCompany({
      'model': 'res.company',
      'method': 'search_read',
      'args': [
        [
          ['id', 'in', ids],
        ],
      ],
      'kwargs': {
        'fields': ['id', 'name'],
        'order': 'name asc',
      },
    });

    if (companiesRes is List) {
      return companiesRes.cast<Map<String, dynamic>>();
    }
    return [];
  }

  /// Convenience helper to retrieve companies and the currently selected company id
  /// for populating dropdowns.
  /// Returns a map: { 'companies': List<Map<String,dynamic>>, 'selectedCompanyId': int? }
  static Future<Map<String, dynamic>> getCompaniesForDropdown() async {
    final companies = await getAllowedCompaniesList();
    final selectedId = await getSelectedCompanyId();
    return {'companies': companies, 'selectedCompanyId': selectedId};
  }

  /// Make authenticated HTTP request with retry logic
  Future<http.Response> makeAuthenticatedRequest(
    String url, {
    Map<String, dynamic>? body,
  }) async {
    final session = await getCurrentSession();
    if (session == null) {
      throw Exception('No active Odoo session');
    }

    final headers = {
      'Cookie': 'session_id=${session.sessionId}',
      'Content-Type': 'application/json',
      'Accept':
          'application/pdf,application/octet-stream,application/json;q=0.9,*/*;q=0.8',
      'X-Requested-With': 'XMLHttpRequest',
      'Referer': '${session.serverUrl}/web',
      'User-Agent': 'Mozilla/5.0 (Linux; Android) FlutterApp/1.0',
    };

    http.Response? lastResponse;
    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        final uri = Uri.parse(url);
        final future = body != null
            ? http.post(uri, headers: headers, body: jsonEncode(body))
            : http.get(uri, headers: headers);
        final response = await future.timeout(const Duration(seconds: 20));

        /// Check for HTML response (session expired)
        final contentType = response.headers['content-type'] ?? '';
        final isHtml =
            contentType.contains('text/html') ||
            (response.bodyBytes.isNotEmpty &&
                String.fromCharCodes(
                  response.bodyBytes.take(64),
                ).toLowerCase().contains('<!doctype html'));

        if (isHtml && attempt < _maxRetries) {
          await refreshSession();
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        /// Retry on server errors
        if ([502, 503, 504].contains(response.statusCode) &&
            attempt < _maxRetries) {
          lastResponse = response;
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        return response;
      } catch (e) {
        if (attempt >= _maxRetries || !_isRetryableError(e)) rethrow;
        final delay = _baseDelay * attempt;
        await Future.delayed(delay);
      }
    }

    if (lastResponse != null) return lastResponse;
    throw Exception('Request to $url failed after $_maxRetries attempts');
  }

  /// Get selected company ID from current session or preferences
  static Future<int?> getSelectedCompanyId() async {
    /// First check if we have it in the cached session
    final session = await getCurrentSession();
    if (session?.companyId != null) {
      return session!.companyId;
    }

    /// Fallback to reading from preferences directly
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt('selected_company_id');
    } catch (_) {
      return null;
    }
  }

  /// Normalise an `allowed_company_ids` list so the **active** company leads it.
  ///
  /// Odoo resolves `env.company` — and therefore the `company_id` default of
  /// every record created over RPC — from `allowed_company_ids[0]`. It ignores
  /// `context['company_id']` entirely (`odoo/api.py::Environment.company`).
  /// Sending `[1, 3]` while company 3 is the active one therefore files new
  /// records under company 1, where a backend user whose company switcher is on
  /// company 3 can never see them — every fleet record rule is
  /// `[('company_id', 'in', company_ids + [False])]`. The app itself keeps
  /// showing those records because it sends the whole allowed list on reads,
  /// which is exactly how "created in the app, missing in Odoo" looks.
  ///
  /// The returned list is deduplicated and keeps insertion order, so the active
  /// company stays at index 0.
  static List<int> orderedAllowedCompanyIds(
    int? activeCompanyId,
    List<int>? allowedCompanyIds,
  ) {
    final rest = (allowedCompanyIds ?? const <int>[]).where((id) => id > 0);
    if (activeCompanyId == null || activeCompanyId <= 0) {
      return <int>{...rest}.toList();
    }
    return <int>{activeCompanyId, ...rest}.toList();
  }

  /// Get selected allowed company IDs from current session or preferences
  static Future<List<int>> getSelectedAllowedCompanyIds() async {
    /// First check if we have it in the cached session
    final session = await getCurrentSession();
    if (session != null && session.allowedCompanyIds.isNotEmpty) {
      return session.allowedCompanyIds;
    }

    /// Fallback to reading from preferences directly
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList('selected_allowed_company_ids') ?? [];
      return raw.map((e) => int.tryParse(e) ?? -1).where((e) => e > 0).toList();
    } catch (_) {
      return [];
    }
  }

  /// Update company selection in current session
  static Future<void> updateCompanySelection({
    required int companyId,
    required List<int> allowedCompanyIds,
  }) async {
    final session = await getCurrentSession();
    if (session == null) {
      return;
    }

    /// Active company first — see [orderedAllowedCompanyIds].
    final List<int> finalAllowedIds = orderedAllowedCompanyIds(
      companyId,
      allowedCompanyIds,
    );

    /// Update session with new company info
    final updatedSession = session.copyWith(
      selectedCompanyId: companyId,
      allowedCompanyIds: finalAllowedIds,
    );

    _cachedSession = updatedSession;
    await updatedSession.saveToPrefs();

    _onSessionUpdated?.call(updatedSession);
  }

  /// Clear company selection from session
  static Future<void> clearCompanySelection() async {
    final session = await getCurrentSession();
    if (session == null) return;

    final updatedSession = session.copyWith(
      selectedCompanyId: null,
      allowedCompanyIds: [],
    );

    _cachedSession = updatedSession;
    await updatedSession.saveToPrefs();

    _onSessionUpdated?.call(updatedSession);
  }

  /// Call Odoo method with company context
  /// Automatically injects company_id and allowed_company_ids into the request context
  static Future<dynamic> callKwWithCompany(
    Map<String, dynamic> payload, {
    int? companyId,
    List<int>? allowedCompanyIds,
  }) async {
    final map = Map<String, dynamic>.from(payload);

    Map<String, dynamic> kwargs = {};
    final rawKwargs = map['kwargs'];
    if (rawKwargs is Map) {
      kwargs = rawKwargs.map((key, value) => MapEntry(key.toString(), value));
    }

    Map<String, dynamic> ctx = {};
    final rawCtx = kwargs['context'];
    if (rawCtx is Map) {
      ctx = rawCtx.map((key, value) => MapEntry(key.toString(), value));
    }

    /// Get company info from parameters, session, or preferences (in that order)
    int? selectedCompany = companyId;
    List<int>? allowed = allowedCompanyIds;

    if (selectedCompany == null || allowed == null) {
      final session = await getCurrentSession();
      selectedCompany ??= session?.companyId ?? await getSelectedCompanyId();
      allowed ??= session?.allowedCompanyIds.isNotEmpty == true
          ? session!.allowedCompanyIds
          : await getSelectedAllowedCompanyIds();
    }

    if (selectedCompany != null) {
      ctx['company_id'] = selectedCompany;

      /// The active company must lead `allowed_company_ids` — that first entry
      /// is what Odoo uses for `env.company`, and so for the `company_id` of
      /// anything this call creates. See [orderedAllowedCompanyIds].
      ctx['allowed_company_ids'] = orderedAllowedCompanyIds(
        selectedCompany,
        allowed,
      );
    }

    kwargs['context'] = ctx;
    map['kwargs'] = kwargs;

    final result = await callWithSession((client) => client.callKw(map));
    _signalIfDashboardData(map);
    return result;
  }

  /// Bumped after every successful create/write/unlink on a fleet record or a
  /// partner (drivers), so the dashboard can refresh itself — its figures are
  /// all derived from those models — without every save screen having to
  /// remember to ask.
  static final ValueNotifier<int> dataWriteSignal = ValueNotifier<int>(0);

  static void _signalIfDashboardData(Map<String, dynamic> call) {
    final model = call['model']?.toString() ?? '';
    final method = call['method']?.toString() ?? '';
    final affectsDashboard =
        model.startsWith('fleet.') || model == 'res.partner';
    const writes = {'create', 'write', 'unlink'};
    if (affectsDashboard && writes.contains(method)) {
      dataWriteSignal.value++;
    }
  }

  /// Logout and clear session
  static Future<void> logout() async {
    /// Clear password from secure storage
    final session = _cachedSession ?? await getCurrentSession();
    if (session?.userId != null) {
      await SecureStorageService.instance.deletePassword(
        'session_password_${session!.userId}',
      );
    }

    _client = null;
    _cachedSession = null;
    _isRefreshing = false;
    _lastAuthTime = null;

    ConnectivityService.instance.setCurrentServerUrl(null);

    final prefs = await SharedPreferences.getInstance();

    /// Only remove account-scoped keys to preserve app settings
    for (final key in accountScopedPrefKeys) {
      await prefs.remove(key);
    }

    _onSessionCleared?.call();
  }

  /// Preference keys that belong to ONE logged-in account and must never
  /// outlive it.
  ///
  /// The last four used to survive both logout and account switching, which
  /// let one database's state act on another:
  ///  * `pending_company_id` takes precedence in company selection and is
  ///    written straight to `res.users.company_id`, guarded only by an
  ///    "is this id allowed" check — ids like 1/2/3 exist in nearly every
  ///    database, so a leftover id from database A passes it in database B.
  ///  * the two `user_profile_pending_*` maps are queued offline profile
  ///    edits that get replayed by `res.users`/`res.partner` writes on the
  ///    next connectivity change — into whichever account is active then.
  ///  * `user_profile` is the cached identity (name, avatar, phone) shown
  ///    before the network fetch returns, so it rendered the previous
  ///    account's details under the new one.
  ///  * `user_profile_hr_fields` caches which HR fields this server's
  ///    `res.users` exposes (they differ across Odoo 17/18/19/20) — a
  ///    per-server fact that must not leak into a session on another one.
  static const List<String> accountScopedPrefKeys = [
    'sessionId',
    'userLogin',
    'database',
    'serverUrl',
    'userId',
    'expiresAt',
    'isLoggedIn',
    'selected_company_id',
    'selected_allowed_company_ids',
    'pending_company_id',
    'user_profile',
    'user_profile_write_date',
    'user_profile_pending_users',
    'user_profile_pending_partner',
    'user_profile_hr_fields',
  ];

  /// Drops every trace of the outgoing account that isn't the session itself
  /// — call before activating a different account (the session keys are
  /// overwritten by the incoming account's own save).
  static Future<void> clearAccountScopedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in const [
        'pending_company_id',
        'user_profile',
        'user_profile_write_date',
        'user_profile_pending_users',
        'user_profile_pending_partner',
        'user_profile_hr_fields',
      ]) {
        await prefs.remove(key);
      }
    } catch (_) {}
  }

  /// Clear cached client
  static void clearClientCache() {
    _client = null;
    _lastAuthTime = null;
  }

  /// Get last used server URL
  static Future<String?> getLastServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('lastServerUrl');
  }

  /// Get last used database
  static Future<String?> getLastDatabase() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('lastDatabase');
  }

  /// Set last server info
  static Future<void> setLastServerInfo({
    required String serverUrl,
    required String database,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastServerUrl', serverUrl);
    await prefs.setString('lastDatabase', database);
  }

  static Future<void> saveSessionFromExistingSession(
    OdooClient client,
    OdooSession session,
    String serverUrl,
    String password,
  ) async {
    final sessionData = AppSessionData(
      odooSession: session,
      password: password,

      /// ❌ no password
      serverUrl: serverUrl,
      database: session.dbName,
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
      selectedCompanyId: session.companyId,
      isStockUser: false,
      allowedCompanyIds: session.allowedCompanies.map((s) => s.id).toList(),
    );

    await sessionData.saveToPrefs();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastServerUrl', serverUrl);
    await prefs.setString('lastDatabase', session.dbName);

    _client = client;
    _cachedSession = sessionData;
    _lastAuthTime = DateTime.now();

    ConnectivityService.instance.setCurrentServerUrl(serverUrl);
    _onSessionUpdated?.call(sessionData);
  }
}
