import 'odoo_field_support.dart';
import 'package:mobo_projects/core/utils/odoo_binary_normalizer.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:mobo_projects/features/login/providers/login_provider.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../exceptions/app_exceptions.dart';
import '../models/appsession.dart';
import '../network/json_cookies_client.dart';
import '../providers/clear_provider.dart';
import 'fleet_capabilities.dart';
import 'secure_storage_service.dart';
import 'connectivity_service.dart';
import 'session_store.dart';
import '../utils/database_expiry.dart';
import '../globalkey/global_keys.dart';
import '../utils/server_url_utils.dart';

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

/// The signed-in Odoo session, and the one way the app sends requests to Odoo.
class OdooSessionManager {
  /// Session state
  static OdooClient? _client;
  static AppSessionData? _cachedSession;
  static Future<bool>? _refreshing;
  static DateTime? _lastAuthTime;

  /// Retry configuration
  static const int _maxRetries = 3;
  static const Duration _baseDelay = Duration(milliseconds: 500);
  static const Duration _sessionCacheValidDuration = Duration(minutes: 5);

  /// Callbacks for session events
  static Function(AppSessionData)? _onSessionUpdated;
  static Function()? _onSessionCleared;
  static Function(String previousId, String id)? _onSessionRotated;

  /// Set callbacks for session lifecycle events.
  ///
  /// [onSessionRotated] gets the id Odoo has replaced and the new one. The
  /// account itself is unchanged.
  static void setSessionCallbacks({
    Function(AppSessionData)? onSessionUpdated,
    Function()? onSessionCleared,
    Function(String previousId, String id)? onSessionRotated,
  }) {
    _onSessionUpdated = onSessionUpdated;
    _onSessionCleared = onSessionCleared;
    _onSessionRotated = onSessionRotated;
  }

  /// Goes up when the user switches accounts or signs out. A request started
  /// before that belongs to someone else; see [callWithSession].
  static int _accountGeneration = 0;

  static bool _sameAccount(AppSessionData a, AppSessionData b) =>
      a.userId == b.userId &&
      a.database == b.database &&
      normalizeServerUrl(a.serverUrl) == normalizeServerUrl(b.serverUrl);

  /// Makes [session] the signed-in one.
  static void _adopt(AppSessionData session, {OdooClient? client}) {
    final previous = _cachedSession;
    if (previous != null && !_sameAccount(previous, session)) {
      _accountGeneration++;
    }
    _cachedSession = session;
    _client = client;
    _lastAuthTime = client == null ? null : DateTime.now();
    ConnectivityService.instance.setCurrentServerUrl(session.serverUrl);
  }

  /// An RPC client for [serverUrl], signed in as [session] when given.
  ///
  /// Use it instead of `OdooClient(...)`: Odoo 19 and later replace a
  /// session's id every few hours, and this client stores the new one. The old
  /// id stops working two minutes later, which would sign the user out.
  static OdooClient newClient(String serverUrl, {OdooSession? session}) {
    final client = OdooClient(
      serverUrl,
      sessionId: session == null ? null : _withLatestId(session),
      httpClient: JsonCookiesClient(),
    );
    if (session != null) _followRotation(client);
    return client;
  }

  /// Goes with every request that sends the session cookie outside the RPC
  /// client. Those answers are not read for a new id, so they must not be the
  /// request that makes Odoo replace it.
  static const Map<String, String> skipSessionRotationHeader = {
    'X-Odoo-Skip-Session-Rotation-Interval': '1',
  };

  /// The ids Odoo has replaced since the app started, and what with.
  static final Map<String, String> _rotatedIds = {};

  /// The id Odoo last replaced [sessionId] with, or [sessionId] itself.
  static String latestSessionId(String sessionId) {
    var id = sessionId;
    for (var next = _rotatedIds[id]; next != null; next = _rotatedIds[id]) {
      id = next;
    }
    return id;
  }

  static OdooSession _withLatestId(OdooSession session) {
    final id = latestSessionId(session.id);
    return id == session.id ? session : session.updateSessionId(id);
  }

  /// Stores the ids Odoo gives [client]'s session as they arrive.
  static void _followRotation(OdooClient client) {
    var stored = client.sessionId?.id ?? '';
    client.sessionStream.listen((_) {
      // Empty by now if that answer said the session expired: the cookie it
      // came with belongs to a new, anonymous one.
      final live = client.sessionId?.id ?? '';
      if (live.isEmpty || live == stored) return;
      final previous = stored;
      stored = live;
      unawaited(_replaceSessionId(previous, live));
    });
  }

  /// Puts [id] wherever [previousId] is stored: the active session, secure
  /// storage and the saved accounts.
  static Future<void> _replaceSessionId(String previousId, String id) async {
    if (previousId.isEmpty || _rotatedIds[previousId] == id) return;
    _rotatedIds[previousId] = id;
    final cached = _cachedSession;
    if (cached != null && cached.sessionId == previousId) {
      _cachedSession = cached.copyWith(
        odooSession: cached.odooSession.updateSessionId(id),
      );
    }
    if (_client?.sessionId?.id == previousId) {
      // Another client got the new id; the shared one is built again with it.
      _client = null;
      _lastAuthTime = null;
    }
    _onSessionRotated?.call(previousId, id);
    try {
      await SessionStore.replaceCurrent(previousId, id);
    } catch (_) {
      // The id in memory is right; it is stored again at the next sign-in.
    }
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
      final client = newClient(saved.serverUrl, session: saved.odooSession);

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
        } catch (_) {
          // The active company alone is enough to carry on.
        }
      }

      final refreshed = saved.copyWith(
        expiresAt: DateTime.now().add(const Duration(hours: 24)),
        selectedCompanyId: companyId,

        /// Target company first — see [orderedAllowedCompanyIds].
        allowedCompanyIds: orderedAllowedCompanyIds(companyId, allowed),
        isStockUser: saved.isStockUser,
      );

      final now = _cachedSession;
      if (now != null && !_sameAccount(now, saved)) return false;
      _adopt(refreshed, client: client);
      await refreshed.saveToPrefs();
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

    return AppSessionData.fromPrefs();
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
  ///
  /// The server is asked which field it defines (newest name first) rather
  /// than trusting `server_version`: a development/`saas~` build of Odoo 20
  /// can report a 19.x version string while already having `date_from`.
  /// The version check only decides when the probe itself fails.
  static Future<String> fleetServiceDateField() async {
    final detected = await OdooFieldSupport.firstAvailable(
      'fleet.vehicle.log.services',
      const ['date_from', 'date'],
    );
    if (detected != null) return detected;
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
    } catch (_) {
      // Odoo expires it by itself.
    }

    throw PortalUserException();
  }

  /// Refuses a login to a database whose subscription has expired, handing
  /// the just-created session back to the server so no live session is left
  /// behind. Reads `expiration_date` from the session info, which Odoo shows
  /// to any authenticated internal user. Fails open: an unreadable date
  /// passes, and Odoo's own rejection of a truly expired database (see
  /// `looksLikeExpiryError`) is still what stops it.
  static Future<void> _assertDatabaseNotExpired(OdooClient client) async {
    if (!await DatabaseExpiry.isExpired(client)) return;
    try {
      await client.destroySession();
    } catch (_) {
      // Odoo expires it by itself.
    }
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
      client = newClient(normalizedUrl);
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
          _followRotation(client);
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
          } catch (_) {
            // Odoo falls back to the user's own company.
          }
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

        _adopt(sessionData, client: client);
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
        if (DatabaseExpiry.looksLikeExpiryError(e.toString())) {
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
              ...skipSessionRotationHeader,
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
  ///
  /// Nothing is made active here: the caller hands the result to
  /// [updateSession], so a switch that fails leaves the current account as it
  /// was.
  static Future<AppSessionData?> resumeStoredSession({
    required String serverUrl,
    required String database,
    required String? sessionId,
    required String password,
    int? expectedUserId,
  }) async {
    if (sessionId == null || sessionId.isEmpty) return null;
    if (serverUrl.isEmpty || database.isEmpty) return null;
    final liveId = latestSessionId(sessionId);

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
      sessionId: liveId,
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

    /// Same gates, in the same order, as every other session-establishing
    /// path, before anything is cached or persisted: expiry first (read from
    /// the session info already in hand -- no extra request), then account
    /// type. Nothing has been adopted yet, so a rejection leaves the
    /// previously active account exactly as it was.
    if (DatabaseExpiry.hasExpired(info['expiration_date'])) {
      throw const DatabaseExpiredException();
    }
    if (isPortalSessionInfo(info)) throw PortalUserException();

    final OdooSession odooSession;
    try {
      /// `get_session_info` carries no `id`, so the cookie supplies it.
      odooSession = OdooSession.fromSessionInfo(info).updateSessionId(liveId);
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

    return sessionData;
  }

  /// Signs in to another account without making it the active one: the caller
  /// hands the result to [updateSession]. The password only ever goes to
  /// [serverUrl], and the current account stays in use until then.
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

    final client = newClient(normalizedUrl);

    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        final odooSession = await client.authenticate(
          database,
          username,
          password,
        );
        _followRotation(client);

        /// Same gates, in the same order, as [loginAndSaveSession]: expiry
        /// first, then account type.
        await _assertDatabaseNotExpired(client);
        await _assertInternalUser(client, odooSession.userId);

        final companies = await _fetchUserCompanies(client, odooSession.userId);
        final companyId = companies['company_id'] as int?;
        return AppSessionData(
          odooSession: odooSession,
          password: password,
          serverUrl: normalizedUrl,
          database: database,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
          selectedCompanyId: companyId,
          allowedCompanyIds: orderedAllowedCompanyIds(
            companyId,
            companies['company_ids'] as List<int>?,
          ),
        );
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
          rethrow;
        }

        if (attempt < _maxRetries && _isRetryableError(e)) {
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        rethrow;
      }
    }

    throw Exception('Authentication failed after $_maxRetries attempts');
  }

  /// Makes [newSession] the active one (account switching).
  ///
  /// When it can't be saved, the account that was active stays active and the
  /// error is thrown.
  static Future<void> updateSession(AppSessionData newSession) async {
    final previous = _cachedSession;
    _adopt(newSession);
    try {
      await newSession.saveToPrefs();
    } catch (_) {
      if (previous != null) {
        _adopt(previous);
        try {
          await previous.saveToPrefs();
        } catch (_) {
          // Storage is failing, and the error of the switch is reported below.
        }
      } else {
        _accountGeneration++;
        _cachedSession = null;
        _client = null;
      }
      rethrow;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastServerUrl', newSession.serverUrl);
    await prefs.setString('lastDatabase', newSession.database);
    _onSessionUpdated?.call(newSession);
  }

  /// Asks Odoo whether the active session still holds, and keeps using it if
  /// so. Callers that arrive while it is being asked share the answer.
  ///
  /// False when the server can't be reached, and when it has ended the session
  /// (e.g. "Log out from all devices"): the user is then signed out. The saved
  /// password is never used to sign back in on its own.
  static Future<bool> refreshSession() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  static Future<bool> _refresh() async {
    final session = await getCurrentSession();
    if (session == null) {
      throw StateError('No Odoo session available. Please login.');
    }
    final generation = _accountGeneration;

    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(
        session.serverUrl,
      );
    } on NoInternetException {
      return false;
    } on ServerUnreachableException {
      return false;
    }

    final info = await fetchSessionInfo(
      serverUrl: session.serverUrl,
      sessionId: latestSessionId(session.sessionId),
    );
    if (generation != _accountGeneration) return false;

    if (info == null || info['uid'] != session.userId) {
      final ended =
          info != null ||
          await isSessionRevoked(
            serverUrl: session.serverUrl,
            sessionId: session.sessionId,
          );
      if (ended && generation == _accountGeneration) await expireSession();
      return false;
    }

    final revived = session.copyWith(
      odooSession: _withLatestId(session.odooSession),
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
    );
    _adopt(
      revived,
      client: newClient(session.serverUrl, session: revived.odooSession),
    );
    await revived.saveToPrefs();
    _onSessionUpdated?.call(revived);
    return true;
  }

  /// Get authenticated client (nullable version)
  static Future<OdooClient?> getClient() async {
    try {
      return await getClientEnsured();
    } catch (e) {
      return null;
    }
  }

  /// The client signed in as the active account. Throws when no one is.
  static Future<OdooClient> getClientEnsured() async {
    var session = await getCurrentSession();
    if (session == null) {
      throw StateError('No Odoo session available. Please login.');
    }

    if (session.isExpired && await refreshSession()) {
      session = await getCurrentSession() ?? session;
    }

    final current = _client;
    if (current != null &&
        _lastAuthTime != null &&
        DateTime.now().difference(_lastAuthTime!) <
            _sessionCacheValidDuration) {
      return current;
    }

    final generation = _accountGeneration;
    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(
        session.serverUrl,
      );
    } on NoInternetException {
      return newClient(session.serverUrl, session: session.odooSession);
    } on ServerUnreachableException {
      return newClient(session.serverUrl, session: session.odooSession);
    }
    if (generation != _accountGeneration) throw AccountChangedException();

    final client = newClient(session.serverUrl, session: session.odooSession);
    final updated = session.copyWith(
      odooSession: client.sessionId,
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
    );
    _adopt(updated, client: client);
    await updated.saveToPrefs();
    return client;
  }

  /// Runs [action] as the active account, once more if Odoo refused it over a
  /// session that turns out to be alive.
  ///
  /// Throws [AccountChangedException] when the user switched accounts or signed
  /// out meanwhile: the answer belongs to the previous account, and must not
  /// reach the screens of the next one.
  static Future<T> callWithSession<T>(
    Future<T> Function(OdooClient client) action,
  ) async {
    final generation = _accountGeneration;
    void ensureSameAccount() {
      if (generation != _accountGeneration) throw AccountChangedException();
    }

    final client = await getClientEnsured();
    ensureSameAccount();

    try {
      final result = await action(client);
      ensureSameAccount();
      return OdooBinaryNormalizer.normalize(result) as T;
    } catch (e) {
      ensureSameAccount();

      /// Don't retry on connectivity issues
      if (e is NoInternetException || e is ServerUnreachableException) {
        rethrow;
      }

      /// The server said the session is gone: sign out and go to Server Setup
      /// rather than letting every screen show its own error.
      if (_looksLikeDeadSession(e) && await _probeRevokedThrottled()) {
        ensureSameAccount();
        await expireSession();
        rethrow;
      }

      /// Retry once on auth errors
      if (_isAuthError(e) && await refreshSession()) {
        final result = await action(await getClientEnsured());
        ensureSameAccount();
        return OdooBinaryNormalizer.normalize(result) as T;
      }

      rethrow;
    }
  }

  /// Safe wrapper for callKw WITHOUT company context injection
  /// Use this only for system-level calls that should not be company-filtered
  /// (e.g., fetching company list, user authentication, etc.)
  static Future<dynamic> safeCallKwWithoutCompany(
    Map<String, dynamic> payload,
  ) {
    return callWithSession((client) => client.callKw(payload));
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

    final result = await _callKwDroppingInvalidReadFields(map);
    _signalIfDashboardData(map);
    return result;
  }

  /// `search_read`/`read` fail in full on the first field the model does not
  /// define (`Invalid field 'x' on 'fleet.vehicle'`) — so one optional-module
  /// column, such as `hr_fleet`'s `driver_employee_id`, empties a whole
  /// picker or screen when a capability answer is wrong or stale.
  ///
  /// Odoo names the offending field, so a read that asked for it is retried
  /// without it. Anything else — other methods, other errors, a field that was
  /// not requested — is rethrown untouched.
  static Future<dynamic> _callKwDroppingInvalidReadFields(
    Map<String, dynamic> map,
  ) async {
    var call = map;
    for (var attempt = 0; ; attempt++) {
      try {
        return await callWithSession((client) => client.callKw(call));
      } catch (e) {
        final field = RegExp(
          r"Invalid field '([^']+)'",
        ).firstMatch(e.toString())?.group(1);
        final kwargs = call['kwargs'];
        final fields = kwargs is Map ? kwargs['fields'] : null;
        final isRead =
            call['method'] == 'search_read' || call['method'] == 'read';
        if (field == null ||
            attempt >= 6 ||
            !isRead ||
            fields is! List ||
            !fields.contains(field)) {
          rethrow;
        }
        if (field.endsWith('employee_id')) {
          FleetCapabilities.markHrFleetAbsent();
        }
        call = {
          ...call,
          'kwargs': {
            ...Map<String, dynamic>.from(kwargs as Map),
            'fields': [
              for (final f in fields)
                if (f != field) f,
            ],
          },
        };
      }
    }
  }

  /// Bumped after every successful create/write/unlink on a fleet record or a
  /// partner (drivers), so the dashboard can refresh itself — its figures are
  /// all derived from those models — without every save screen having to
  /// remember to ask.
  static final ValueNotifier<int> dataWriteSignal = ValueNotifier<int>(0);

  /// For changes that alter the dashboard figures without a fleet write
  /// (e.g. which service types count as fuel).
  static void notifyDashboardDataChanged() => dataWriteSignal.value++;

  static void _signalIfDashboardData(Map<String, dynamic> call) {
    final model = call['model']?.toString() ?? '';
    final method = call['method']?.toString() ?? '';
    final affectsDashboard =
        model.startsWith('fleet.') || model == 'res.partner';
    const writes = {
      'create',
      'write',
      'unlink',
      'copy',
      'toggle_active',
      'action_archive',
      'action_unarchive',
    };
    if (affectsDashboard && writes.contains(method)) {
      dataWriteSignal.value++;
    }
  }

  /// True only when the server answered and says [sessionId] is no longer
  /// signed in. Network errors, timeouts and non-200 replies are NOT revoked.
  static Future<bool> isSessionRevoked({
    required String serverUrl,
    required String sessionId,
  }) async {
    if (sessionId.isEmpty) return false;
    try {
      final response = await http
          .post(
            Uri.parse('$serverUrl/web/session/get_session_info'),
            headers: {
              HttpHeaders.cookieHeader:
                  'session_id=${latestSessionId(sessionId)}',
              HttpHeaders.contentTypeHeader: 'application/json',
              ...skipSessionRotationHeader,
            },
            body: jsonEncode({
              'jsonrpc': '2.0',
              'method': 'call',
              'params': <String, dynamic>{},
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        /// Newer Odoo answers a dead session on this route with an HTML
        /// 401/403/404 page instead of JSON. That only means "revoked" if the
        /// server itself is up, so confirm with the public login page.
        if (const {401, 403, 404}.contains(response.statusCode)) {
          return _serverIsUp(serverUrl);
        }
        return false;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        return false;
      }
      final err = decoded['error'];
      if (err != null) {
        /// Odoo's code 100 / SessionExpiredException is a definitive "gone".
        final gone =
            err is Map &&
            (err['code'] == 100 ||
                err.toString().contains('SessionExpiredException'));
        return gone;
      }
      final result = decoded['result'];
      if (result is! Map) {
        return false;
      }
      return result['uid'] is! int;
    } catch (_) {
      return false;
    }
  }

  /// Signs out and returns to Server Setup if the server says the current
  /// session is gone. Returns true when it did. Safe to call after any
  /// unexplained failure: unreachable servers and timeouts never count.
  static Future<bool> expireIfRevoked() async {
    try {
      final session = await getCurrentSession();
      if (session == null) return false;
      if (!await isSessionRevoked(
        serverUrl: session.serverUrl,
        sessionId: session.odooSession.id,
      )) {
        return false;
      }
      if (!_isActive(session)) return false;
      await expireSession();
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _isActive(AppSessionData session) {
    final now = _cachedSession;
    return now == null || _sameAccount(now, session);
  }

  static Future<bool> _serverIsUp(String serverUrl) async {
    try {
      final r = await http
          .get(Uri.parse('$serverUrl/web/login'))
          .timeout(const Duration(seconds: 10));
      return r.statusCode >= 200 && r.statusCode < 400;
    } catch (_) {
      return false;
    }
  }

  /// Errors that can mean "the server no longer knows this session": Odoo's
  /// own expired-session error, or an HTML page where JSON was expected.
  static bool _looksLikeDeadSession(Object e) {
    if (e is OdooSessionExpiredException) return true;
    if (e is FormatException) return true;
    final msg = e.toString().toLowerCase();
    return msg.contains('<!doctype html') ||
        msg.contains('session expired') ||
        msg.contains('sessionexpired') ||
        msg.contains('401') ||
        msg.contains('403') ||
        msg.contains('404');
  }

  static DateTime? _lastRevokedProbe;
  static String? _lastProbedId;
  static bool? _lastProbeResult;

  /// One probe per session and few seconds, so a screen firing many failing
  /// calls at once doesn't hit the server for each of them.
  static Future<bool> _probeRevokedThrottled() async {
    final session = await getCurrentSession();
    if (session == null) return false;
    final now = DateTime.now();
    final last = _lastRevokedProbe;
    if (last != null &&
        _lastProbedId == session.sessionId &&
        now.difference(last) < const Duration(seconds: 5) &&
        _lastProbeResult != null) {
      return _lastProbeResult!;
    }
    _lastRevokedProbe = now;
    _lastProbedId = session.sessionId;
    _lastProbeResult = null;
    final revoked = await isSessionRevoked(
      serverUrl: session.serverUrl,
      sessionId: session.sessionId,
    );
    if (_lastProbedId == session.sessionId) _lastProbeResult = revoked;
    return revoked;
  }

  static bool _expiring = false;
  static const String sessionExpiredMessage =
      'Your session has expired. Please sign in again.';

  /// Ends the local session and lands on Server Setup with the reason.
  static Future<void> expireSession() async {
    if (_expiring) return;
    _expiring = true;
    try {
      final context = navigatorKey.currentContext;
      if (context != null && context.mounted) {
        await ClearProviders.clearAllProviders(context);
      }
      try {
        await logout();
      } catch (_) {
        // Server Setup opens either way.
      }
      navigatorKey.currentState?.pushNamedAndRemoveUntil(
        '/server_setup',
        (route) => false,
        arguments: {'initialErrorMessage': sessionExpiredMessage},
      );
    } finally {
      _expiring = false;
    }
  }

  /// Logout and clear session
  static Future<void> logout() async {
    /// Clear password from secure storage
    final session = await getCurrentSession();

    /// End the session on the server too, otherwise the cookie stays valid.
    if (session != null) {
      await endServerSession(
        serverUrl: session.serverUrl,
        sessionId: session.sessionId,
      );
      try {
        await SecureStorageService.instance.deletePassword(
          AppSessionData.passwordKey(
            serverUrl: session.serverUrl,
            database: session.database,
            userLogin: session.userLogin,
          ),
        );
      } catch (_) {
        // The rest still has to go.
      }
    }

    _accountGeneration++;
    _refreshing = null;
    _client = null;
    _cachedSession = null;
    _lastAuthTime = null;

    ConnectivityService.instance.setCurrentServerUrl(null);

    try {
      await SessionStore.clearCurrent();
    } catch (_) {
      // Ended on the server above, which leaves the id worthless.
    }

    final prefs = await SharedPreferences.getInstance();

    /// Only remove account-scoped keys to preserve app settings
    for (final key in accountScopedPrefKeys) {
      await prefs.remove(key);
    }

    _onSessionCleared?.call();
  }

  /// Ends [sessionId] on the server. Offline it ends by itself, once Odoo
  /// expires it.
  static Future<void> endServerSession({
    required String serverUrl,
    required String sessionId,
  }) async {
    if (serverUrl.isEmpty || sessionId.isEmpty) return;
    try {
      await http
          .post(
            Uri.parse('$serverUrl/web/session/destroy'),
            headers: {
              HttpHeaders.cookieHeader:
                  'session_id=${latestSessionId(sessionId)}',
              HttpHeaders.contentTypeHeader: 'application/json',
            },
            body: jsonEncode({
              'jsonrpc': '2.0',
              'method': 'call',
              'params': <String, dynamic>{},
            }),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Nothing else to do from here.
    }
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
    'pending_company_owner',
    'company_currency',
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
        'pending_company_owner',
        'user_profile',
        'user_profile_write_date',
        'user_profile_pending_users',
        'user_profile_pending_partner',
        'user_profile_hr_fields',
      ]) {
        await prefs.remove(key);
      }
    } catch (_) {
      // Preferences that can't be written hold nothing of this account.
    }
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
}
