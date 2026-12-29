import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/models/appsession.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/utils/database_expiry.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/odoo_server_database.dart';

/// What the sign-in screens do next.
enum LoginResult {
  success,
  twoFactorRequired,
  invalidCredentials,
  networkError,

  /// Credentials were correct, but the account is a portal (share) user.
  /// Kept distinct from [invalidCredentials] so the screen can explain *why*
  /// rather than implying the password was wrong.
  portalUser,

  /// The database's subscription/trial has expired. Distinct from
  /// [invalidCredentials] so the screen can say so instead of implying the
  /// password or database name was wrong.
  databaseExpired,
}

/// The server refused `/web/database/list` (`list_db = False`), as opposed to
/// answering with an empty list.
class DatabaseListDisabledException implements Exception {
  const DatabaseListDisabledException();
  static const message =
      'The database manager has been disabled by the administrator.';
}

/// How Odoo answered a sign-in.
enum LoginStatus { success, twoFactorEnabled, failed, databaseExpired }

/// State of the sign-in screens: the server, its databases and the credentials.
class LoginProvider with ChangeNotifier {
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  bool urlCheck = false;
  bool disableFields = false;
  String? database;

  /// The server hides its database list but settles on one itself
  /// (`db_name` / a single-database `dbfilter`); the name is read at sign-in.
  bool serverPicksDatabase = false;

  /// The server hides its list; [database] is the one last signed into on it.
  bool usesRememberedDatabase = false;
  String? errorMessage;
  bool isLoading = false;
  bool isLoadingDatabases = false;
  List<String> dropdownItems = [];
  OdooClient? client;
  bool obscurePassword = true;
  List<String> _previousUrls = [];
  List<String> get previousUrls => _previousUrls;

  /// The database last used on each server address.
  final Map<String, String> _serverDatabaseMap = {};

  bool _disposed = false;
  String _selectedProtocol = 'https://';
  String get selectedProtocol => _selectedProtocol;
  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  final TextEditingController urlController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  LoginProvider() {
    _loadSavedCredentials();
  }

  /// Counts the database lookups, so that the answer of an earlier one, for an
  /// address the user has since changed, is dropped.
  int _lookup = 0;

  /// Try to find a saved database for the current URL, handling protocol differences
  String? _resolveSavedDatabaseForUrl(String fullUrl) {
    /// Exact match first
    if (_serverDatabaseMap.containsKey(fullUrl)) {
      return _serverDatabaseMap[fullUrl];
    }

    /// Try alternate protocol (http <-> https)
    String alt;
    if (fullUrl.startsWith('https://')) {
      alt = 'http://${fullUrl.substring(8)}';
    } else if (fullUrl.startsWith('http://')) {
      alt = 'https://${fullUrl.substring(7)}';
    } else {
      alt = 'https://$fullUrl';
      if (_serverDatabaseMap.containsKey(alt)) return _serverDatabaseMap[alt];
      alt = 'http://$fullUrl';
      if (_serverDatabaseMap.containsKey(alt)) return _serverDatabaseMap[alt];
      return null;
    }
    if (_serverDatabaseMap.containsKey(alt)) {
      return _serverDatabaseMap[alt];
    }

    /// Normalize trailing slash differences
    String stripSlash(String u) =>
        u.endsWith('/') ? u.substring(0, u.length - 1) : u;
    final noSlash = stripSlash(fullUrl);
    if (_serverDatabaseMap.containsKey(noSlash)) {
      return _serverDatabaseMap[noSlash];
    }
    final altNoSlash = stripSlash(alt);
    if (_serverDatabaseMap.containsKey(altNoSlash)) {
      return _serverDatabaseMap[altNoSlash];
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    urlController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Drives the Sign In/Add Account button's loading state for callers
  /// outside this provider (e.g. `CredentialsScreen._addNewAccount`, which
  /// runs its own auth flow instead of [login]).
  void setLoading(bool value) {
    isLoading = value;
    _safeNotifyListeners();
  }

  void togglePasswordVisibility() {
    obscurePassword = !obscurePassword;
    notifyListeners();
  }

  void setProtocol(String protocol) {
    _selectedProtocol = protocol;
    notifyListeners();
  }

  /// Persist a full server URL (including protocol) into history immediately
  Future<void> seedUrlToHistory(String fullUrl) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (fullUrl.isEmpty) return;
      List<String> urls = prefs.getStringList('previous_server_urls') ?? [];

      /// Normalize trailing slash
      String u = fullUrl.endsWith('/')
          ? fullUrl.substring(0, fullUrl.length - 1)
          : fullUrl;

      /// Move to front if already exists
      urls.removeWhere((e) => e == u);
      urls.insert(0, u);
      if (urls.length > 10) {
        urls = urls.take(10).toList();
      }
      await prefs.setStringList('previous_server_urls', urls);
      _previousUrls = urls;
      _safeNotifyListeners();
    } catch (_) {
      // The address is only missing from the suggestions.
    }
  }

  Future<void> _loadSavedCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      /// 1) Start with any explicitly saved history from previous logins
      final historyUrls = prefs.getStringList('previous_server_urls') ?? [];

      /// We'll maintain insertion order and uniqueness
      final Set<String> orderedUnique = <String>{};

      /// Helper to add if non-empty and normalized
      String normalize(String url) {
        String u = url.trim();
        if (u.isEmpty) return u;

        /// Ensure protocol prefix for consistency in display/saving
        if (!u.startsWith('http://') && !u.startsWith('https://')) {
          u = '$_selectedProtocol$u';
        }
        if (u.endsWith('/')) u = u.substring(0, u.length - 1);
        return u;
      }

      void addUrl(String? url) {
        if (url == null) return;
        final normalized = normalize(url);
        if (normalized.isEmpty) return;
        orderedUnique.add(normalized);
      }

      /// 2) Last used server info (persists across logout) - prefer to show first
      try {
        final lastFromPrefs = prefs.getString('lastServerUrl');

        /// If missing in prefs directly, also try through manager API
        if (lastFromPrefs != null && lastFromPrefs.isNotEmpty) {
          addUrl(lastFromPrefs);
        } else {
          final lastViaMgr = await OdooSessionManager.getLastServerUrl();
          addUrl(lastViaMgr);
        }
      } catch (_) {
        // One suggestion less.
      }

      /// 3) Add current session server (if any)
      try {
        final current = await OdooSessionManager.getCurrentSession();
        addUrl(current?.serverUrl);
      } catch (_) {
        // One suggestion less.
      }

      /// 4) Add any stored account URLs from SessionService (initialized in AppEntry)
      for (final acc in SessionService.instance.storedAccounts) {
        addUrl(acc['url']?.toString());
        addUrl(acc['serverUrl']?.toString());
      }

      /// 5) Finally, append historyUrls (keeps their order, deduped by set)
      for (final u in historyUrls) {
        addUrl(u);
      }

      _previousUrls = orderedUnique.toList();

      /// Load server-database mappings
      /// 4.a) Preferred: consolidated JSON map
      try {
        final rawMap = prefs.getString('server_db_map');
        if (rawMap != null && rawMap.isNotEmpty) {
          final Map<String, dynamic> decoded = Map<String, dynamic>.from(
            jsonDecode(rawMap),
          );
          decoded.forEach((k, v) {
            if (v is String && v.isNotEmpty) {
              _serverDatabaseMap[k] = v;
            }
          });
        }
      } catch (_) {
        // Unreadable record: the user picks the database again.
      }

      /// 4.b) Backward-compat: one key per server
      const perServerPrefix = 'server_db_';
      for (final key in prefs.getKeys()) {
        if (!key.startsWith(perServerPrefix) || key == 'server_db_map') {
          continue;
        }
        final dbName = prefs.get(key);
        if (dbName is String) {
          _serverDatabaseMap[key.substring(perServerPrefix.length)] = dbName;
        }
      }

      /// Also seed mapping from lastServerUrl/lastDatabase if present
      final lastServer = prefs.getString('lastServerUrl');
      final lastDb = prefs.getString('lastDatabase');
      if ((lastServer != null && lastServer.isNotEmpty) &&
          (lastDb != null && lastDb.isNotEmpty)) {
        _serverDatabaseMap[lastServer] = lastDb;
      }

      _isInitialized = true;
      _safeNotifyListeners();
    } catch (e) {
      _isInitialized = true;
      _safeNotifyListeners();
    }
  }

  /// Makes a session opened by the two-factor sign-in the active account.
  Future<void> onLoginSuccessFromSession(
    Map<String, dynamic> sessionInfo, {
    required String login,
    required String password2,
    required String serverUrls,
    required String databses,
    required String sessionId,
  }) async {
    /// The OTP flow reaches here with the server's raw `session_info`,
    /// which already carries `is_internal_user` (Odoo computes it as
    /// `base.group_user` membership) — so the portal check costs nothing
    /// extra on this path. Absent key means an older or unusual server:
    /// treat it as internal rather than locking a valid user out.
    if (OdooSessionManager.isPortalSessionInfo(sessionInfo)) {
      throw PortalUserException();
    }

    /// `get_session_info` carries no id, so the cookie supplies it.
    final odooSession = OdooSession.fromSessionInfo(
      sessionInfo,
    ).updateSessionId(sessionId);
    final companyId = odooSession.companyId > 0 ? odooSession.companyId : null;

    final session = AppSessionData(
      odooSession: odooSession,
      password: password2,
      serverUrl: serverUrls,
      database: odooSession.dbName.isNotEmpty ? odooSession.dbName : databses,
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
      selectedCompanyId: companyId,
      allowedCompanyIds: OdooSessionManager.orderedAllowedCompanyIds(
        companyId,
        odooSession.allowedCompanies.map((c) => c.id).toList(),
      ),
    );

    /// The account signed in until now, if any, must leave nothing behind
    /// that could be sent to this one.
    await OdooSessionManager.clearAccountScopedState();
    await OdooSessionManager.updateSession(session);
    await SessionService.instance.storeAccount(session, password2);

    notifyListeners();
  }

  Future<void> _saveCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fullUrl = getFullUrl();

      /// Save server URL to history
      List<String> urls = prefs.getStringList('previous_server_urls') ?? [];
      if (fullUrl.isNotEmpty && !urls.contains(fullUrl)) {
        urls.insert(0, fullUrl);
        if (urls.length > 10) {
          urls = urls.take(10).toList();
        }
        await prefs.setStringList('previous_server_urls', urls);
        _previousUrls = urls;
      }

      /// Save server-database mapping
      if (fullUrl.isNotEmpty && database != null && database!.isNotEmpty) {
        /// Backward-compat per-key storage
        await prefs.setString('server_db_$fullUrl', database!);
        _serverDatabaseMap[fullUrl] = database!;

        /// Consolidated JSON map for reliable retrieval
        try {
          final existing = prefs.getString('server_db_map');
          final Map<String, dynamic> map =
              existing != null && existing.isNotEmpty
              ? Map<String, dynamic>.from(jsonDecode(existing))
              : <String, dynamic>{};
          map[fullUrl] = database!;
          await prefs.setString('server_db_map', jsonEncode(map));
        } on FormatException {
          await prefs.setString(
            'server_db_map',
            jsonEncode({fullUrl: database!}),
          );
        }
      }
    } catch (_) {
      // Signed in all the same; the address just isn't suggested next time.
    }
  }

  String _normalizeUrl(String url) {
    String normalizedUrl = url.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = '$_selectedProtocol$normalizedUrl';
    }
    if (normalizedUrl.endsWith('/')) {
      normalizedUrl = normalizedUrl.substring(0, normalizedUrl.length - 1);
    }
    return normalizedUrl;
  }

  String getFullUrl() {
    final url = urlController.text.trim();
    if (url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    return '$_selectedProtocol$url';
  }

  String extractProtocol(String fullUrl) {
    if (fullUrl.startsWith('https://')) return 'https://';
    if (fullUrl.startsWith('http://')) return 'http://';
    return _selectedProtocol;
  }

  String extractDomain(String fullUrl) {
    if (fullUrl.startsWith('https://')) return fullUrl.substring(8);
    if (fullUrl.startsWith('http://')) return fullUrl.substring(7);
    return fullUrl;
  }

  void setUrlFromFullUrl(String fullUrl) {
    final protocol = extractProtocol(fullUrl);
    final domain = extractDomain(fullUrl);
    _selectedProtocol = protocol;
    urlController.text = domain;
  }

  void clearForm() {
    urlController.clear();
    emailController.clear();
    passwordController.clear();
    database = null;
    serverPicksDatabase = false;
    usesRememberedDatabase = false;
    dropdownItems.clear();
    urlCheck = false;
    errorMessage = null;
    isLoading = false;
    isLoadingDatabases = false;
    disableFields = false;
    notifyListeners();
  }

  /// Asks the server typed in for its databases and selects the likeliest one.
  Future<void> fetchDatabaseList() async {
    final lookup = ++_lookup;
    bool isCurrent() => !_disposed && lookup == _lookup;

    void fail(String message) {
      _resetDatabaseState();
      errorMessage = message;
    }

    final typed = urlController.text.trim();
    if (typed.isEmpty || !isValidUrl(typed)) {
      fail(
        typed.isEmpty
            ? 'Please enter a server URL first.'
            : 'Please enter a valid server URL.',
      );
      isLoadingDatabases = false;
      _safeNotifyListeners();
      return;
    }

    /// Preserve the current selection while reloading
    final previousSelection = database;
    final baseUrl = _normalizeUrl(typed);
    final fullUrl = getFullUrl();

    isLoadingDatabases = true;
    urlCheck = false;
    serverPicksDatabase = false;
    usesRememberedDatabase = false;
    errorMessage = null;
    dropdownItems = [];
    _safeNotifyListeners();

    try {
      final databases = await _databasesOf(
        baseUrl,
        timeout: const Duration(seconds: 25),
      );
      if (!isCurrent()) return;
      if (databases.isEmpty) {
        await _settleHiddenDatabase(
          baseUrl,
          'No databases found on this server.',
          isCurrent,
        );
        return;
      }

      dropdownItems = databases.toSet().toList()..sort();
      urlCheck = true;

      /// Persist the validated URL to history immediately so suggestions work before the first login
      if (!_previousUrls.contains(fullUrl)) await seedUrlToHistory(fullUrl);
      final lastUsed = await _lastDatabaseOn(fullUrl);
      if (!isCurrent()) return;

      final candidates = [
        _resolveSavedDatabaseForUrl(fullUrl),
        previousSelection,
        lastUsed,
      ];
      database = candidates.firstWhere(
        dropdownItems.contains,
        orElse: () => dropdownItems.first,
      );
    } on DatabaseListDisabledException {
      await _settleHiddenDatabase(
        baseUrl,
        DatabaseListDisabledException.message,
        isCurrent,
      );
    } on TlsException catch (e) {
      /// A server that only speaks http:// breaks the handshake too, which is
      /// the one case where another protocol helps.
      final mismatch = _isCertificateProblem(e)
          ? null
          : await _protocolMismatchMessage(baseUrl);
      if (isCurrent()) fail(mismatch ?? _certificateMessage);
    } on HttpException catch (e) {
      final mismatch = await _protocolMismatchMessage(baseUrl);
      if (isCurrent()) {
        fail(
          mismatch ??
              'The server returned an invalid HTTP response (${e.message}). Please verify the server URL and protocol.',
        );
      }
    } on SocketException catch (e) {
      if (!isCurrent()) return;
      if (e.toString().contains('Network is unreachable')) {
        fail(
          'No internet connection. Please check your network settings and try again.',
        );
      } else if (e.toString().contains('Connection refused')) {
        fail(
          'Server is not responding. Please verify the server URL and ensure the server is running.',
        );
      } else {
        fail(
          'Network error occurred. Please check your internet connection and server URL.',
        );
      }
    } on TimeoutException {
      if (isCurrent()) {
        fail(
          'Connection timed out. The server may be slow or unreachable. Please try again.',
        );
      }
    } on FormatException {
      if (isCurrent()) {
        fail(
          'This does not look like an Odoo server. Please verify the server URL.',
        );
      }
    } catch (_) {
      if (isCurrent()) {
        fail(
          'Unable to load the database list. Please verify the server URL and try again.',
        );
      }
    } finally {
      if (isCurrent()) {
        isLoadingDatabases = false;
        _safeNotifyListeners();
      }
    }
  }

  /// The databases [baseUrl] lists.
  ///
  /// Throws [DatabaseListDisabledException] when the server hides them, and a
  /// [FormatException] when the answer is not Odoo's.
  Future<List<String>> _databasesOf(
    String baseUrl, {
    required Duration timeout,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final body = await () async {
        final request = await client.postUrl(
          Uri.parse('$baseUrl/web/database/list'),
        );
        request.headers.set('Content-Type', 'application/json');
        request.write(
          jsonEncode({
            'jsonrpc': '2.0',
            'method': 'call',
            'params': {},
            'id': 1,
          }),
        );
        final response = await request.close();
        return response.transform(utf8.decoder).join();
      }().timeout(timeout);
      final answer = jsonDecode(body);
      if (answer is! Map) {
        throw const FormatException('Invalid database list response');
      }

      /// `list_db = False`: Odoo answers with an `error`, or with no list.
      if (answer['error'] != null || answer['result'] == null) {
        throw const DatabaseListDisabledException();
      }
      final result = answer['result'];
      if (result is! List) {
        throw const FormatException('Invalid database list response');
      }
      return [for (final name in result) name.toString()];
    } finally {
      client.close(force: true);
    }
  }

  /// The database of the last session, if it was on the server at [fullUrl].
  Future<String?> _lastDatabaseOn(String fullUrl) async {
    String key(String url) => url
        .trim()
        .replaceFirst(RegExp('^https?://'), '')
        .replaceFirst(RegExp(r'/$'), '');
    final lastUrl = await OdooSessionManager.getLastServerUrl();
    if (lastUrl == null || key(lastUrl) != key(fullUrl)) return null;
    return OdooSessionManager.getLastDatabase();
  }

  /// The list is refused or empty. Falls back, in order, to the database the
  /// server picks itself, then the one last signed into on that server;
  /// otherwise reports [failureMessage]. Changes nothing once [isCurrent] says
  /// the user has moved on to another address.
  Future<void> _settleHiddenDatabase(
    String baseUrl,
    String failureMessage,
    bool Function() isCurrent,
  ) async {
    if (await OdooServerDatabase.serverPicksDatabase(baseUrl)) {
      if (!isCurrent()) return;
      serverPicksDatabase = true;
      database = null;
      urlCheck = true;
      return;
    }
    final remembered = await OdooServerDatabase.rememberedDatabase(baseUrl);
    if (!isCurrent()) return;
    if (remembered != null) {
      usesRememberedDatabase = true;
      database = remembered;
      urlCheck = true;
      return;
    }
    final mismatch = await _protocolMismatchMessage(baseUrl);
    if (!isCurrent()) return;
    errorMessage = mismatch ?? failureMessage;
    urlCheck = false;
  }

  static const _certificateMessage =
      'The server\'s security certificate could not be verified. Check the '
      'address, or ask your administrator to install a valid certificate.';

  static bool _isCertificateProblem(Object error) {
    final text = error.toString().toUpperCase();
    return text.contains('CERTIFICATE') || text.contains('HOSTNAME MISMATCH');
  }

  /// Probes the other scheme; a message when it lists databases, else null.
  Future<String?> _protocolMismatchMessage(String baseUrl) async {
    final usesHttps = baseUrl.startsWith('https://');
    final swapped = usesHttps
        ? baseUrl.replaceFirst('https://', 'http://')
        : baseUrl.replaceFirst('http://', 'https://');
    if (!await _listsDatabases(swapped)) return null;
    return usesHttps
        ? 'Protocol mismatch. This server does not support HTTPS. Try switching to HTTP.'
        : 'Protocol mismatch. This server requires HTTPS. Try switching to HTTPS.';
  }

  /// True only if [baseUrl] answers `/web/database/list` with a non-empty list.
  Future<bool> _listsDatabases(String baseUrl) async {
    try {
      final databases = await _databasesOf(
        baseUrl,
        timeout: const Duration(seconds: 8),
      );
      return databases.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void _resetDatabaseState() {
    database = null;
    serverPicksDatabase = false;
    usesRememberedDatabase = false;
    urlCheck = false;
    dropdownItems = [];
  }

  String _formatOdooError(OdooException e) {
    final message = e.message.toLowerCase();
    if (message.contains('404') || message.contains('not found')) {
      return 'Server not found. Please verify your server URL is correct and the server is running.';
    } else if (message.contains('403') || message.contains('forbidden')) {
      return 'Access denied. The server may not allow database listing or requires authentication.';
    } else if (message.contains('500') ||
        message.contains('internal server error')) {
      return 'Server error occurred. Please contact your system administrator or try again later.';
    } else if (message.contains('timeout') || message.contains('timed out')) {
      return 'Connection timed out. Please check your internet connection and try again.';
    } else if (message.contains('ssl') || message.contains('certificate')) {
      return _certificateMessage;
    } else if (message.contains('connection refused') ||
        message.contains('refused')) {
      return 'Connection refused. Please verify the server URL and port number are correct.';
    } else {
      return 'Unable to connect to server. Please check your server URL and internet connection.';
    }
  }

  void setDatabase(String? value) {
    database = value;
    notifyListeners();
  }

  Future<LoginResult> login(BuildContext context) async {
    if (!(formKey.currentState?.validate() ?? false)) {
      return LoginResult.invalidCredentials;
    }
    if (database == null || database!.isEmpty) {
      errorMessage = 'Please select a database first.';
      _safeNotifyListeners();
      return LoginResult.invalidCredentials;
    }

    isLoading = true;
    errorMessage = null;
    disableFields = true;
    _safeNotifyListeners();

    try {
      final serverUrl = _normalizeUrl(urlController.text);
      final userLogin = emailController.text.trim();
      final password = passwordController.text;

      if (serverUrl.isEmpty || userLogin.isEmpty || password.isEmpty) {
        throw Exception('Please fill in all required fields.');
      }

      final loginSuccess = await OdooSessionManager.loginAndSaveSession(
        serverUrl: serverUrl,
        database: database!,
        userLogin: userLogin,
        password: password,
      );

      if (loginSuccess == LoginStatus.success) {
        await _saveCredentials();
        await _setAuthenticationTimestamp();

        return LoginResult.success;
      } else if (loginSuccess == LoginStatus.twoFactorEnabled) {
        return LoginResult.twoFactorRequired;
      } else if (loginSuccess == LoginStatus.databaseExpired) {
        errorMessage = DatabaseExpiredException.message;
        return LoginResult.databaseExpired;
      }
      errorMessage = 'Login failed. Please check your credentials.';
      return LoginResult.invalidCredentials;
    } on PortalUserException catch (e) {
      /// Correct password, wrong kind of account. Must precede the generic
      /// handlers below, which would otherwise report it as bad credentials.
      errorMessage = e.message;
      return LoginResult.portalUser;
    } on SocketException catch (e) {
      if (e.toString().contains('Network is unreachable')) {
        errorMessage =
            'No internet connection. Please check your network settings.';
      } else if (e.toString().contains('Connection refused')) {
        errorMessage =
            'Server is not responding. Please verify the server URL is correct.';
      } else {
        errorMessage =
            'Network error occurred. Please check your internet connection and server URL.';
      }
      return LoginResult.networkError;
    } on TimeoutException {
      errorMessage =
          'Connection timed out. The server may be slow or unreachable. Please try again.';
      return LoginResult.networkError;
    } on OdooException catch (e) {
      final message = e.message.toLowerCase();
      if (DatabaseExpiry.looksLikeExpiryError(message)) {
        errorMessage = DatabaseExpiredException.message;
        return LoginResult.databaseExpired;
      } else if (message.contains('invalid login') ||
          message.contains('access denied')) {
        errorMessage =
            'Incorrect email or password. Please check your login credentials.';
      } else if (message.contains('database')) {
        errorMessage =
            'Database access failed. Please verify the selected database is correct.';
      } else {
        errorMessage = _formatOdooError(e);
      }
      return LoginResult.invalidCredentials;
    } catch (e) {
      if (DatabaseExpiry.looksLikeExpiryError(e.toString())) {
        errorMessage = DatabaseExpiredException.message;
        return LoginResult.databaseExpired;
      }
      errorMessage =
          'Login failed. Please check your credentials and server settings.';
      return LoginResult.invalidCredentials;
    } finally {
      isLoading = false;
      disableFields = false;
      _safeNotifyListeners();
    }
  }

  Future<void> _setAuthenticationTimestamp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentTime = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt('lastSuccessfulAuth', currentTime);
    } catch (_) {
      // Only used to show when the user last signed in.
    }
  }

  bool isValidUrl(String url) {
    try {
      String urlToValidate = url.trim();
      if (!urlToValidate.startsWith('http://') &&
          !urlToValidate.startsWith('https://')) {
        urlToValidate = '$_selectedProtocol$urlToValidate';
      }
      final uri = Uri.parse(urlToValidate);
      return uri.hasScheme && uri.host.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  bool get isFormReady {
    return urlController.text.trim().isNotEmpty &&
        emailController.text.trim().isNotEmpty &&
        passwordController.text.trim().isNotEmpty &&
        ((database != null && database!.isNotEmpty) || serverPicksDatabase) &&
        !isLoading &&
        !isLoadingDatabases;
  }
}
