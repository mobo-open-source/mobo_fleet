import 'package:mobo_projects/core/utils/odoo_binary_normalizer.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/appsession.dart';
import '../utils/server_url_utils.dart';
import 'odoo_session_manager.dart';
import 'secure_storage_service.dart';
import 'session_store.dart';

/// The accounts saved on this device, and which of them is in use.
class SessionService extends ChangeNotifier {
  static final SessionService instance = SessionService._internal();
  factory SessionService() => instance;
  SessionService._internal();

  AppSessionData? _currentSession;
  bool _isInitialized = false;
  List<Map<String, dynamic>> _storedAccounts = [];

  AppSessionData? get currentSession => _currentSession;
  bool get isInitialized => _isInitialized;
  bool get hasValidSession => _currentSession != null;
  List<Map<String, dynamic>> get storedAccounts => _storedAccounts;

  Future<void> initialize() async {
    if (_isInitialized) {
      return;
    }

    /// Set up session callbacks
    OdooSessionManager.setSessionCallbacks(
      onSessionUpdated: (sessionModel) {
        updateSession(sessionModel);
      },
      onSessionCleared: () {
        clearSession();
      },
      onSessionRotated: _rememberRotatedId,
    );

    /// Load current session
    _currentSession = await OdooSessionManager.getCurrentSession();

    /// Load stored accounts
    await _loadStoredAccounts();

    /// Migrate passwords from SharedPreferences to secure storage
    await _migratePasswordsToSecureStorage();

    /// Auto-store current session if not already stored
    if (_currentSession != null) {
      await _autoStoreCurrentSession();
    }

    _isInitialized = true;

    notifyListeners();
  }

  void updateSession(AppSessionData newSession) {
    _currentSession = newSession;
    unawaited(_syncStoredAccountSession(newSession));
    notifyListeners();
  }

  /// Keeps the stored account's session id in step with the live session.
  ///
  /// Switching back into an account replays this id rather than logging in
  /// again, so a stale one would send a two-factor account through the TOTP
  /// challenge it had already cleared. Writes only when the id actually
  /// changed — this runs on every session update.
  Future<void> _syncStoredAccountSession(AppSessionData session) async {
    try {
      final sessionId = session.sessionId;
      if (sessionId.isEmpty) return;

      final index = _storedAccounts.indexWhere(
        (account) =>
            account['userId']?.toString() == session.userId.toString() &&
            normalizeServerUrl(account['serverUrl']?.toString() ?? '') ==
                normalizeServerUrl(session.serverUrl) &&
            account['database'] == session.database,
      );
      if (index == -1) return;

      if (_storedAccounts[index]['sessionId'] == sessionId) return;

      _storedAccounts[index]['sessionId'] = sessionId;
      _storedAccounts[index]['lastLogin'] = DateTime.now().toIso8601String();
      await _saveStoredAccountsWithRetry();
    } catch (_) {
      // That account asks for its password on the next switch.
    }
  }

  /// Odoo replaced a session's id: keeps the new one wherever the old one was.
  Future<void> _rememberRotatedId(String previousId, String id) async {
    final current = _currentSession;
    if (current != null && current.sessionId == previousId) {
      _currentSession = current.copyWith(
        odooSession: current.odooSession.updateSessionId(id),
      );
    }
    var changed = false;
    for (final account in _storedAccounts) {
      if (account['sessionId'] != previousId) continue;
      account['sessionId'] = id;
      changed = true;
    }
    if (changed) await _saveStoredAccountsWithRetry();
  }

  /// Keeps the stored "Switch Accounts" entry for the currently active
  /// account in step with the live profile.
  ///
  /// Without this, editing your name or photo on the Profile screen only
  /// ever updated `ProfileProvider`'s in-memory copy — the row this same
  /// account shows as itself in the Switch Accounts list (and the row
  /// another saved account would see for it) kept showing whatever
  /// name/photo was captured back when the account was first stored or
  /// last switched into.
  Future<void> updateCurrentAccountDisplay({
    String? name,
    String? imageBase64,
  }) async {
    if (_currentSession == null) return;

    final index = _storedAccounts.indexWhere(
      (account) =>
          account['userId']?.toString() == _currentSession!.userId.toString() &&
          normalizeServerUrl(account['serverUrl']?.toString() ?? '') ==
              normalizeServerUrl(_currentSession!.serverUrl) &&
          account['database'] == _currentSession!.database,
    );
    if (index == -1) return;

    var changed = false;
    if (name != null &&
        name.isNotEmpty &&
        _storedAccounts[index]['userName'] != name) {
      _storedAccounts[index]['userName'] = name;
      _storedAccounts[index]['name'] = name;
      changed = true;
    }
    if (imageBase64 != null &&
        imageBase64.isNotEmpty &&
        _storedAccounts[index]['imageBase64'] != imageBase64) {
      _storedAccounts[index]['imageBase64'] = imageBase64;
      changed = true;
    }
    if (!changed) return;

    await _saveStoredAccountsWithRetry();
    notifyListeners();
  }

  void clearSession() {
    _currentSession = null;
    notifyListeners();
  }

  /// Signs out of every account on this device: the sessions, the saved
  /// accounts and their passwords. One step that fails (a flaky keystore)
  /// never keeps the others from running.
  Future<void> logout() async {
    final others = [
      for (final account in _storedAccounts)
        if (!_isCurrent(account)) account,
    ];

    try {
      await OdooSessionManager.logout();
    } catch (_) {
      // The rest still has to go.
    }

    await _clearStoredAccountsData();

    try {
      await SecureStorageService.instance.clearAll();
    } catch (_) {
      // Every session is ended on the server, so no saved id still works.
    }

    clearSession();
    for (final account in others) {
      _endOnServer(account);
    }
  }

  bool _isCurrent(Map<String, dynamic> account) {
    final current = _currentSession;
    return current != null &&
        account['userId']?.toString() == current.userId.toString() &&
        account['database'] == current.database &&
        normalizeServerUrl(account['serverUrl']?.toString() ?? '') ==
            normalizeServerUrl(current.serverUrl);
  }

  /// Ends a forgotten account's session in Odoo too, without waiting for it:
  /// nothing on the phone could reach it any more.
  void _endOnServer(Map<String, dynamic> account) {
    unawaited(
      OdooSessionManager.endServerSession(
        serverUrl: account['serverUrl']?.toString() ?? '',
        sessionId: account['sessionId']?.toString() ?? '',
      ),
    );
  }

  /// Account management methods

  Future<void> _loadStoredAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> storedAccountsJson =
          prefs.getStringList('stored_accounts') ?? [];

      _storedAccounts = storedAccountsJson
          .map((json) {
            try {
              final decoded = Map<String, dynamic>.from(jsonDecode(json));
              return decoded;
            } catch (e) {
              return null;
            }
          })
          .where((account) => account != null)
          .cast<Map<String, dynamic>>()
          .toList();

      await _loadAccountSessionIds();

      /// Clean up any duplicate accounts
      await _cleanupDuplicateAccounts();

      notifyListeners();
    } catch (e) {
      _storedAccounts = [];
    }
  }

  /// What tells one saved account from another.
  static String _identityOf(Map<String, dynamic> account) =>
      '${normalizeServerUrl(account['serverUrl']?.toString() ?? '')}'
      '::${account['database']}::${account['userId']}';

  /// Fills in the saved accounts' session ids from secure storage. A list an
  /// older version saved with the ids in it is saved again without them.
  Future<void> _loadAccountSessionIds() async {
    var hadPlainIds = false;
    for (final account in _storedAccounts) {
      if (account['sessionId']?.toString().isNotEmpty == true) {
        hadPlainIds = true;
      } else {
        account['sessionId'] = await SessionStore.ofAccount(
          _identityOf(account),
        );
      }
    }
    if (hadPlainIds) await _saveStoredAccountsWithRetry();
  }

  Future<void> _autoStoreCurrentSession() async {
    if (_currentSession == null) return;

    /// Check if current session is already stored
    final currentExists = _storedAccounts.any(
      (account) =>
          account['userId']?.toString() == _currentSession!.userId.toString() &&
          normalizeServerUrl(account['serverUrl']?.toString() ?? '') ==
              normalizeServerUrl(_currentSession!.serverUrl) &&
          account['database'] == _currentSession!.database,
    );

    if (!currentExists) {
      await storeAccount(_currentSession!, '');

      /// Store with empty password initially
    }
  }

  Future<void> _cleanupDuplicateAccounts() async {
    final uniqueAccounts = <String, Map<String, dynamic>>{};

    for (final account in _storedAccounts) {
      final userId = account['userId']?.toString() ?? '';
      final serverUrl = normalizeServerUrl(
        account['serverUrl']?.toString() ?? '',
      );
      final database = account['database']?.toString() ?? '';

      if (userId.isEmpty || serverUrl.isEmpty || database.isEmpty) {
        continue;
      }

      final key = '${userId}_${serverUrl}_$database';

      if (!uniqueAccounts.containsKey(key)) {
        uniqueAccounts[key] = account;
      } else {
        final existing = uniqueAccounts[key]!;
        final currentHasPassword =
            account['password']?.toString().isNotEmpty == true;
        final existingHasPassword =
            existing['password']?.toString().isNotEmpty == true;

        if (currentHasPassword && !existingHasPassword) {
          uniqueAccounts[key] = account;
        }
      }
    }

    final originalCount = _storedAccounts.length;
    _storedAccounts = uniqueAccounts.values.toList();

    if (_storedAccounts.length != originalCount) {
      await _saveStoredAccountsWithRetry();
    }
  }

  Future<void> storeAccount(
    AppSessionData session,
    String password, {
    bool markAsCurrent = true,
  }) async {
    try {
      String? imageBase64;
      String userDisplayName = session.userLogin;

      /// Try to fetch user details including image.
      ///
      /// Uses a client scoped to THIS session, never
      /// `OdooSessionManager.getClient()`'s shared one: right after an "Add
      /// Account" / "Switch Account" flow that shared client can still be
      /// authenticated as a different account, so reading `[session.userId]`
      /// through it risked caching the wrong person's name and photo into
      /// this row — permanently, since every Switch Accounts render reads it
      /// first.
      try {
        final client = OdooSessionManager.newClient(
          session.serverUrl,
          session: session.odooSession,
        );
        final userDetails = OdooBinaryNormalizer.normalize(
          await client.callKw({
            'model': 'res.users',
            'method': 'read',
            'args': [
              [session.userId],
              ['name', 'image_128'],
            ],
            'kwargs': {},
          }),
        );

        if (userDetails is List && userDetails.isNotEmpty) {
          final user = userDetails.first as Map;
          final n = user['name'];
          if (n != null && n != false) {
            userDisplayName = n.toString();
          }
          final img = user['image_128'];
          if (img != null && img != false) {
            imageBase64 = img.toString();
          }
        }
      } catch (_) {
        // The name and photo already saved for this account are kept below.
      }

      /// A failed read must not wipe what this account already shows: keep
      /// the stored photo/name when the fresh fetch came back empty.
      final previous = _storedAccounts.cast<Map<String, dynamic>?>().firstWhere(
        (a) =>
            a?['userId']?.toString() == session.userId.toString() &&
            normalizeServerUrl(a?['serverUrl']?.toString() ?? '') ==
                normalizeServerUrl(session.serverUrl) &&
            a?['database'] == session.database,
        orElse: () => null,
      );
      if (previous != null) {
        if (imageBase64 == null || imageBase64.isEmpty) {
          imageBase64 = previous['imageBase64']?.toString();
        }
        if (userDisplayName == session.userLogin) {
          final prevName = previous['userName']?.toString();
          if (prevName != null && prevName.isNotEmpty) {
            userDisplayName = prevName;
          }
        }
      }

      /// Create account data (WITHOUT password - stored securely)
      final accountData = {
        'id': session.userId.toString(),
        'name': userDisplayName,
        'email': session.userLogin,
        'url': normalizeServerUrl(session.serverUrl),
        'database': session.database,
        'username': session.userLogin,
        'isCurrent': markAsCurrent,
        'lastLogin': DateTime.now().toIso8601String(),
        'imageBase64': imageBase64?.isNotEmpty == true ? imageBase64 : null,

        /// Keep compatibility fields
        'userId': session.userId.toString(),
        'userName': userDisplayName,
        'serverUrl': normalizeServerUrl(session.serverUrl),

        /// Kept in memory only: the id and the password are stored in secure
        /// storage.
        'sessionId': OdooSessionManager.latestSessionId(session.sessionId),
      };

      /// Mark all other accounts as not current only if this account is being marked as current
      if (markAsCurrent) {
        for (var account in _storedAccounts) {
          account['isCurrent'] = false;
        }
      }

      /// Check if account already exists. `url` is normalized on both sides
      /// -- a raw `==` here let the same server, saved via two different
      /// screens (one with a trailing slash, one without), compare as
      /// unequal and get stored as a second, duplicate row.
      final existingIndex = _storedAccounts.indexWhere(
        (account) =>
            account['userId']?.toString() == accountData['userId'] &&
            normalizeServerUrl(account['serverUrl']?.toString() ?? '') ==
                normalizeServerUrl(
                  accountData['serverUrl']?.toString() ?? '',
                ) &&
            account['database'] == accountData['database'],
      );

      if (existingIndex != -1) {
        _storedAccounts[existingIndex] = accountData;
      } else {
        _storedAccounts.insert(0, accountData);
      }

      await _saveStoredAccountsWithRetry();

      /// Catch any duplicate this call just created or exposed right away,
      /// rather than leaving it until the next app start.
      await _cleanupDuplicateAccounts();

      await _storePassword(session, password);

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> _storePassword(AppSessionData session, String password) async {
    try {
      await SecureStorageService.instance.storePassword(
        AppSessionData.passwordKey(
          serverUrl: session.serverUrl,
          database: session.database,
          userLogin: session.userLogin,
        ),
        password,
      );
    } catch (_) {
      // The account's session still works; it asks for the password after it.
    }
  }

  /// The key [AppSessionData.passwordKey] gives a saved account.
  static String _passwordKeyOf(Map<String, dynamic> account) =>
      AppSessionData.passwordKey(
        serverUrl: account['serverUrl']?.toString() ?? '',
        database: account['database']?.toString() ?? '',
        userLogin: (account['username'] ?? account['email'])?.toString() ?? '',
      );

  /// Where older versions kept a saved account's password: without the server,
  /// so two servers with the same database name and user share it.
  static List<String> _oldPasswordKeysOf(Map<String, dynamic> account) => [
    'password_${account['id'] ?? account['userId']}_${account['database']}',
    'password_${account['username'] ?? account['email']}_${account['database']}',
  ];

  /// The saved password of [accountData], or null.
  ///
  /// One stored by an older version is only used when no other saved account
  /// shares its key: it could belong to that one, and would be sent to the
  /// wrong server.
  Future<String?> retrievePassword(Map<String, dynamic> accountData) async {
    try {
      final storage = SecureStorageService.instance;
      final password = await storage.getPassword(_passwordKeyOf(accountData));
      if (password != null && password.isNotEmpty) return password;

      final identity = _identityOf(accountData);
      for (final key in _oldPasswordKeysOf(accountData)) {
        final shared = _storedAccounts.any(
          (other) =>
              _identityOf(other) != identity &&
              _oldPasswordKeysOf(other).contains(key),
        );
        if (shared) continue;
        final old = await storage.getPassword(key);
        if (old != null && old.isNotEmpty) return old;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveStoredAccountsWithRetry() async {
    int maxRetries = 3;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        final prefs = await SharedPreferences.getInstance();

        for (final account in _storedAccounts) {
          final sessionId = account['sessionId']?.toString() ?? '';
          if (sessionId.isEmpty) continue;
          await SessionStore.saveForAccount(_identityOf(account), sessionId);
        }
        final updatedAccountsJson = [
          for (final account in _storedAccounts)
            jsonEncode({...account}..remove('sessionId')),
        ];

        await prefs.setStringList('stored_accounts', updatedAccountsJson);

        return;
      } catch (_) {
        // After the last attempt the list stays as it was last saved.
        if (attempt < maxRetries) {
          await Future.delayed(Duration(milliseconds: 100 * attempt));
        }
      }
    }
  }

  Future<void> removeStoredAccount(int accountIndex) async {
    if (accountIndex < 0 || accountIndex >= _storedAccounts.length) {
      return;
    }

    final accountData = _storedAccounts[accountIndex];

    _storedAccounts.removeAt(accountIndex);
    await _saveStoredAccountsWithRetry();
    await _forgetAccountSecrets(accountData);
    if (!_isCurrent(accountData)) _endOnServer(accountData);
    notifyListeners();
  }

  /// Drops the removed account's password and session id from secure storage.
  ///
  /// The account list is only the visible half: leaving them behind would keep
  /// what the user has asked the app to forget, and would silently re-arm the
  /// account if the same login were added again.
  Future<void> _forgetAccountSecrets(Map<String, dynamic> accountData) async {
    final storage = SecureStorageService.instance;
    try {
      await SessionStore.clearForAccount(_identityOf(accountData));
      await storage.deletePassword(_passwordKeyOf(accountData));
      for (final key in _oldPasswordKeysOf(accountData)) {
        final shared = _storedAccounts.any(
          (other) => _oldPasswordKeysOf(other).contains(key),
        );
        if (!shared) await storage.deletePassword(key);
      }
    } catch (_) {
      // The session is ended on the server, so what is left opens nothing.
    }
  }

  Future<void> _clearStoredAccountsData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('stored_accounts');
    } catch (_) {
      // The list below is what the app shows; the ids it names are gone.
    }
    _storedAccounts = [];
  }

  /// Migrate passwords from SharedPreferences to secure storage
  Future<void> _migratePasswordsToSecureStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      /// Check if migration already done
      if (prefs.getBool('passwords_migrated') == true) {
        return;
      }

      final secureStorage = SecureStorageService.instance;

      /// Migrate all password keys from SharedPreferences
      final allKeys = prefs.getKeys();
      for (final key in allKeys) {
        if (key.startsWith('password_')) {
          final password = prefs.getString(key);
          if (password != null && password.isNotEmpty) {
            await secureStorage.storePassword(key, password);
            await prefs.remove(key);
          }
        }
      }

      /// Mark migration as complete
      await prefs.setBool('passwords_migrated', true);
    } catch (_) {
      // Tried again at the next start.
    }
  }
}
