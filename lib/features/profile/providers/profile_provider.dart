import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/exceptions/app_exceptions.dart';
import '../../../core/globalkey/global_keys.dart';
import '../../../core/models/appsession.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/odoo_error_text.dart';
import '../../../shared/services/account_identity.dart';
import '../../../shared/services/connection_error.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import 'profile_writes.dart';

/// What became of the changes handed to [ProfileProvider.save].
class ProfileSaveResult {
  /// Changes Odoo has accepted.
  final Map<String, dynamic> saved = {};

  /// Changes kept on this phone until there is a connection.
  final Map<String, dynamic> waiting = {};

  /// Changes that were not accepted, and why.
  final List<ProfileRefusal> refused = [];
}

/// "Phone: ...", one line for every one of [refusals].
String describeRefusals(List<ProfileRefusal> refusals) => refusals
    .map((r) => '${profileChangeLabel(r.change)}: ${r.reason}')
    .join('\n');

/// A profile change that was not accepted.
class ProfileRefusal {
  ProfileRefusal(this.change, this.reason, {required this.byOdoo});

  final Map<String, dynamic> change;
  final String reason;

  /// Whether Odoo itself said no, so that trying again is pointless.
  final bool byOdoo;
}

/// Loads and saves the user's profile, keeping changes made offline until they can be sent.
class ProfileProvider extends ChangeNotifier {
  ProfileProvider() {
    final connectivity = ConnectivityService.instance;
    _hasInternet = connectivity.lastKnownInternetReachable;
    _internetSub = connectivity.onInternetChanged.listen((hasInternet) {
      _hasInternet = hasInternet;
      notifyListeners();
      if (hasInternet) processPendingUpdates();
    });
    _serverSub = connectivity.onServerChanged.listen((reachable) {
      if (reachable) processPendingUpdates();
    });
  }

  bool _isLoading = true;

  /// The profile as Odoo has it, and with the waiting changes over it.
  Map<String, dynamic>? _fetched;
  Map<String, dynamic>? _userData;
  Uint8List? _userAvatar;
  String? _shownPhoto;
  String? _error;
  bool _hasInternet = true;

  /// Whether the last [fetchUserProfile] failed because the server could not
  /// be reached, rather than because of something it answered.
  bool _isConnectivityFailure = false;
  bool get isConnectivityFailure => _isConnectivityFailure;

  /// The account everything here belongs to, see [accountIdentity].
  String? _owner;
  Future<void>? _restored;

  /// Changes made without a connection, by the names the profile shows them
  /// under. Only ever sent as [_owner].
  Map<String, dynamic> _queue = {};
  Timer? _retry;

  /// The last save or send. They run one after another, so that an older
  /// value never lands after a newer one.
  Future<void> _last = Future<void>.value();

  /// Goes up with every load, and when the account changes: only the newest
  /// load may show its answer.
  int _fetches = 0;

  List<Map<String, dynamic>> _countries = [];
  List<Map<String, dynamic>> _states = [];
  int? _statesCountryId;
  bool _isLoadingCountries = false;
  bool _isLoadingStates = false;

  StreamSubscription<bool>? _internetSub;
  StreamSubscription<bool>? _serverSub;

  static const String _cacheKeyUser = 'user_profile';
  static const String _cacheKeyPending = 'user_profile_pending_users';
  static const String _cacheKeyHrFields = 'user_profile_hr_fields';

  /// A photo on a slow connection takes a while; after this the change waits
  /// for a better one.
  static const Duration _writeTimeout = Duration(seconds: 60);
  static const Duration _retryDelay = Duration(seconds: 30);

  bool get isLoading => _isLoading;
  Map<String, dynamic>? get userData => _userData;
  Uint8List? get userAvatar => _userAvatar;

  /// Why the last load failed, ready to show.
  String? get error => _error;
  bool get hasInternet => _hasInternet;
  List<Map<String, dynamic>> get countries => _countries;
  List<Map<String, dynamic>> get states => _states;
  bool get isLoadingCountries => _isLoadingCountries;
  bool get isLoadingStates => _isLoadingStates;

  String normalizeForEdit(dynamic value) {
    if (value == null) return '';
    if (value is bool) return value ? 'true' : '';
    final s = value.toString().trim();
    return (s.toLowerCase() == 'false' || s.isEmpty) ? '' : s;
  }

  /// Which `res.partner` field holds the mobile number on THIS server, and
  /// whether that question has actually been answered yet.
  ///
  /// Odoo removed `mobile` from `res.partner` in 19 — 17 and 18 have both
  /// `phone` and `mobile`, while 19 keeps only `phone`. So the field
  /// genuinely doesn't exist on 19 and must be left out of every read and
  /// write, while still being used normally on 17/18.
  ///
  /// Three states, deliberately distinguished:
  ///   * `_mobileFieldResolved == false` → not probed yet (or the probe
  ///     failed and must be retried).
  ///   * resolved with a name → use that field.
  ///   * resolved with `null` → this server has no mobile field at all.
  bool _mobileFieldResolved = false;
  String? _mobileFieldName;

  /// True once the server has been probed and it really has no mobile field.
  bool get serverHasNoMobileField =>
      _mobileFieldResolved &&
      _mobileFieldName == null &&
      !(_hasUserMobilePhoneField && _hasLinkedEmployee);

  /// Forgets the probe result so the next call re-detects.
  ///
  /// Essential on account switch: a cached `'mobile'` from an Odoo 17
  /// server would otherwise be asked of an Odoo 19 one, which has no such
  /// field and refuses the call.
  void resetMobileFieldDetection() {
    _mobileFieldResolved = false;
    _mobileFieldName = null;
  }

  /// Resolves the mobile field name, or throws when the server couldn't be
  /// asked (so callers can tell "absent" apart from "unknown" instead of
  /// quietly discarding data).
  ///
  /// Uses `fields_get`, NOT `ir.model.fields`: `base.group_user` (an
  /// ordinary employee, not an ERP/Settings admin) has ZERO access to
  /// `ir.model.fields` on every supported Odoo release — that model is
  /// granted only to `group_erp_manager`. Probing it as a normal user
  /// always raised an AccessError here, so mobile-field resolution silently
  /// failed for every non-admin account. `fields_get` reads the model's own
  /// field registry directly and requires no such right.
  Future<String?> _resolvePartnerMobileFieldName() async {
    if (_mobileFieldResolved) return _mobileFieldName;

    final fieldsInfo = await OdooSessionManager.callKwWithCompany({
      'model': 'res.partner',
      'method': 'fields_get',
      'args': [],
      'kwargs': {
        'allfields': ['mobile_phone', 'x_studio_mobile_phone', 'mobile'],
        'attributes': <String>[],
      },
    });

    final present = <String>{
      if (fieldsInfo is Map)
        for (final k in fieldsInfo.keys) k.toString(),
    };

    /// A custom/Studio field wins over the standard one when a database has
    /// both.
    _mobileFieldName = const ['mobile_phone', 'x_studio_mobile_phone', 'mobile']
        .cast<String?>()
        .firstWhere((f) => present.contains(f), orElse: () => null);
    _mobileFieldResolved = true;
    return _mobileFieldName;
  }

  /// Best-effort variant for the read path, where a failed probe should
  /// just mean "don't request the field this time" rather than an error.
  Future<String?> _getPartnerMobileFieldName() async {
    try {
      return await _resolvePartnerMobileFieldName();
    } catch (_) {
      return null;
    }
  }

  /// The connected server's major Odoo version (17, 18, 19, ...), resolved
  /// once per session from the already-cached session data (no extra RPC).
  /// Used to gate UI that should only differ on a specific version — e.g.
  /// hiding the read-only "Company" field on Profile Details for Odoo 17.
  int? _serverMajorVersion;
  bool get isOdoo17 => _serverMajorVersion == 17;

  Future<void> _resolveServerVersion() async {
    if (_serverMajorVersion != null) return;
    try {
      _serverMajorVersion = await OdooSessionManager.getServerMajorVersion();
    } catch (_) {
      /// Leave unresolved so the next fetch retries instead of permanently
      /// treating the version as unknown.
    }
  }

  /// Whether the connected server has the HR module installed, which adds
  /// `job_title` / `work_phone` / the `private_*` address fields directly
  /// on `res.users` (related to `hr.employee`). Without HR, "Job Title" and
  /// "Phone" are only `res.partner.function` / `res.partner.phone` —
  /// generic Contacts fields with no employee record behind them.
  ///
  /// With HR installed, the Employees app shows `hr.employee.job_title` /
  /// `work_phone`, and its "Private Information" tab shows the `private_*`
  /// fields — all entirely separate storage from `res.partner`. Writing
  /// only the partner fields leaves the Employees app card the user
  /// actually checks unchanged, which looks like the edit silently failed.
  ///
  /// Detected via `res.users.fields_get`, never `ir.model.fields` — see
  /// `_resolvePartnerMobileFieldName` above for why that would silently
  /// fail (AccessError) for every non-admin account.
  bool _hrFieldsResolved = false;
  bool _hasJobTitleField = false;
  bool _hasWorkPhoneField = false;

  /// `res.users.mobile_phone` (HR's "Work Mobile"). On Odoo 19+ `res.partner`
  /// has no mobile field at all, so with HR installed this is where the
  /// number lives; on 17/18 it is mirrored alongside `res.partner.mobile`.
  bool _hasUserMobilePhoneField = false;
  bool _hasEmployeeIdField = false;
  bool _hasPrivateAddressFields = false;

  /// Whether `res.users.job_title` itself is writable. True on Odoo 17/18.
  /// False on Odoo 19: the `hr` module dropped `readonly=False` from that
  /// one related field there, so a write to it silently updates an
  /// in-memory cache value that's never persisted, no error, no effect.
  /// `fields_get`'s own `readonly` attribute reflects this directly, so
  /// this is detected rather than guessed from a version number.
  bool _jobTitleWritableViaUsers = false;

  /// Whether the CURRENT account actually has an `hr.employee` linked —
  /// as opposed to `_hasEmployeeIdField`, which only means the *field*
  /// exists on this server's `res.users` model (HR installed).
  bool get _hasLinkedEmployee {
    final id = _userData?['employee_id'];
    return id is List && id.isNotEmpty && id[0] != null;
  }

  /// Forgets the probe result so the next call re-detects. HR module
  /// presence is a per-server fact, so this must be re-probed on account
  /// switch just like the partner mobile field.
  void resetHrFieldDetection() {
    _hrFieldsResolved = false;
    _hasJobTitleField = false;
    _hasWorkPhoneField = false;
    _hasUserMobilePhoneField = false;
    _hasEmployeeIdField = false;
    _hasPrivateAddressFields = false;
    _jobTitleWritableViaUsers = false;
  }

  static const List<String> _privateAddressFieldNames = [
    'private_street',
    'private_street2',
    'private_city',
    'private_zip',
    'private_state_id',
    'private_country_id',
  ];

  Map<String, bool> _hrFieldsSnapshot() => {
    'hasJobTitleField': _hasJobTitleField,
    'hasWorkPhoneField': _hasWorkPhoneField,
    'hasUserMobilePhoneField': _hasUserMobilePhoneField,
    'hasEmployeeIdField': _hasEmployeeIdField,
    'hasPrivateAddressFields': _hasPrivateAddressFields,
    'jobTitleWritableViaUsers': _jobTitleWritableViaUsers,
  };

  void _applyHrFieldsSnapshot(Map<String, dynamic> map) {
    _hasJobTitleField = map['hasJobTitleField'] == true;
    _hasWorkPhoneField = map['hasWorkPhoneField'] == true;
    _hasUserMobilePhoneField = map['hasUserMobilePhoneField'] == true;
    _hasEmployeeIdField = map['hasEmployeeIdField'] == true;
    _hasPrivateAddressFields = map['hasPrivateAddressFields'] == true;
    _jobTitleWritableViaUsers = map['jobTitleWritableViaUsers'] == true;
  }

  /// Loads a previously-persisted probe result for the active account.
  /// Returns whether one was found and applied.
  Future<bool> _loadHrFieldsCache() async {
    final snapshot = await _readStored(_cacheKeyHrFields);
    if (snapshot == null) return false;
    _applyHrFieldsSnapshot(snapshot);
    _hrFieldsResolved = true;
    return true;
  }

  /// Which `res.users` HR fields this server actually has, and which are
  /// actually writable there — this differs across Odoo 17/18/19 (see
  /// `jobTitleWritableViaUsers`), so it's resolved once per account and
  /// persisted so the profile screen shows and writes the right fields
  /// immediately — including on an offline cold start, before any network
  /// round-trip could otherwise answer this question.
  Future<void> _resolveHrFields() async {
    if (_hrFieldsResolved) return;

    if (await _loadHrFieldsCache()) {
      /// Cached from an earlier session against this same account. Still
      /// worth refreshing in case HR was installed/uninstalled since, but
      /// that must not block callers on a network round-trip they don't
      /// need — the cached values already let the profile screen work
      /// correctly, offline included.
      unawaited(_probeHrFields());
      return;
    }

    await _probeHrFields();
  }

  Future<void> _probeHrFields() async {
    try {
      /// One `fields_get` call covers existence AND writability (via the
      /// `readonly` attribute) in a single round-trip, and — critically —
      /// needs no `ir.model.access` grant on the model being introspected,
      /// unlike `ir.model.fields`.
      final fieldsInfo = await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'fields_get',
        'args': [],
        'kwargs': {
          'allfields': [
            'job_title',
            'work_phone',
            'mobile_phone',
            'employee_id',
            ..._privateAddressFieldNames,
          ],
          'attributes': ['readonly'],
        },
      });

      final info = <String, dynamic>{
        if (fieldsInfo is Map)
          for (final entry in fieldsInfo.entries)
            entry.key.toString(): entry.value,
      };

      bool isReadonly(String name) {
        final desc = info[name];
        return desc is Map && desc['readonly'] == true;
      }

      _hasJobTitleField = info.containsKey('job_title');
      _hasWorkPhoneField = info.containsKey('work_phone');
      _hasUserMobilePhoneField = info.containsKey('mobile_phone');
      _hasEmployeeIdField = info.containsKey('employee_id');
      _jobTitleWritableViaUsers = _hasJobTitleField && !isReadonly('job_title');
      _hasPrivateAddressFields = _privateAddressFieldNames.every(
        info.containsKey,
      );
      _hrFieldsResolved = true;
      await _store(_cacheKeyHrFields, _hrFieldsSnapshot());
    } catch (_) {
      /// Leave unresolved so the next fetch retries the probe instead of
      /// permanently assuming HR isn't installed.
    }
  }

  /// Loads the profile and the countries, for the profile screens.
  Future<void> initialize() async {
    await fetchUserProfile();
    if (_countries.isEmpty) await loadCountries();
  }

  /// Takes over [session]'s account: shows its stored profile, and brings back
  /// the changes that still have to be sent.
  Future<void> _restore(AppSessionData session) {
    final owner = accountIdentity(session);
    if (_owner == owner) return _restored!;
    if (_owner != null) resetState();
    _owner = owner;
    return _restored = _restoreStored(owner);
  }

  Future<void> _restoreStored(String owner) async {
    final profile = await _readStored(_cacheKeyUser);
    final queue = await _readStored(_cacheKeyPending);
    if (_owner != owner) return;
    _fetched ??= profile;
    if (queue != null) _queue = queue;
    if (_fetched != null) _isLoading = false;
    _show();
  }

  /// What [_store] kept under [key] for this account. Anything stored for
  /// another account, or by an older version that did not say whose it was, is
  /// removed instead.
  Future<Map<String, dynamic>?> _readStored(String key) async {
    final owner = _owner;
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(key);
    if (stored == null) return null;
    try {
      final map = jsonDecode(stored) as Map<String, dynamic>;
      if (map['owner'] == owner) return map['data'] as Map<String, dynamic>;
    } catch (_) {
      // Unreadable, and removed below.
    }
    await prefs.remove(key);
    return null;
  }

  /// Keeps [data] for this account, until [_readStored].
  Future<void> _store(String key, Map<String, dynamic> data) async {
    final owner = _owner;
    final prefs = await SharedPreferences.getInstance();
    if (owner == null || _owner != owner) return;
    if (data.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, jsonEncode({'owner': owner, 'data': data}));
    }
  }

  /// Puts the waiting changes over the profile, and tells the screens.
  void _show() {
    final fetched = _fetched;
    _userData = fetched == null ? null : {...fetched, ..._queue};

    final photo = _userData?['image_1920'];
    if (photo != _shownPhoto) {
      _shownPhoto = photo is String ? photo : null;
      _userAvatar = _decodePhoto(photo);
    }
    notifyListeners();
  }

  /// Null when there is no photo: never set, or removed in Odoo.
  Uint8List? _decodePhoto(Object? photo) {
    if (photo is! String || photo.isEmpty || photo == 'false') return null;
    try {
      return base64Decode(photo);
    } on FormatException {
      return null;
    }
  }

  /// Reads a field's display value, treating `null`/`''`/the literal
  /// string `'false'` (Odoo's own RPC representation of an empty field) as
  /// "not set".
  String? _val(dynamic v) {
    if (v == null) return null;
    final s = v.toString();
    return (s.isEmpty || s == 'false') ? null : s;
  }

  /// Reads the profile. Afterwards [error] is null, or says why it couldn't be
  /// read; what was shown before stays.
  Future<void> fetchUserProfile({bool forceRefresh = false}) async {
    final session = await OdooSessionManager.getCurrentSession();
    if (session == null) {
      _isLoading = false;
      notifyListeners();
      return;
    }
    await _restore(session);
    if (_owner != accountIdentity(session)) return;

    final fetch = ++_fetches;

    /// Only show loading state if we have no cached data
    /// This allows silent background refresh when data exists
    if (_userData == null) _isLoading = true;
    _error = null;
    _isConnectivityFailure = false;
    notifyListeners();

    try {
      final data = await _readProfile(session.userId);

      /// A newer load, or another account, has taken over.
      if (fetch != _fetches) return;

      _fetched = data;
      _show();

      /// Keeps the "Switch Accounts" row for this same account in step
      /// with whatever the server just returned.
      unawaited(
        SessionService.instance.updateCurrentAccountDisplay(
          name: _val(data['name']),
          imageBase64: _val(data['image_128']),
        ),
      );
      await _store(_cacheKeyUser, data);
      if (_queue.isNotEmpty) unawaited(processPendingUpdates());
    } on AccountChangedException {
      // The new account loads its own profile.
    } catch (e) {
      if (fetch == _fetches) {
        _error = OdooErrorText.message(e);
        _isConnectivityFailure = isConnectionError(e);
      }
    } finally {
      if (fetch == _fetches) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// The user's own record, with what the profile takes from the employee and
  /// the contact behind it.
  Future<Map<String, dynamic>> _readProfile(int userId) async {
    /// Detect HR's res.users.job_title/work_phone/private_* before the
    /// read so they can be requested by name — an unconditional read
    /// would throw an invalid-field error on installs without the HR
    /// module.
    await _resolveHrFields();
    await _resolveServerVersion();

    /// Read basic user fields from res.users (exclude unsupported fields like 'mobile')
    const coreFields = [
      'name',
      'login',
      'email',

      /// phone/mobile live on res.partner; we will fetch them from partner below
      'website',
      'function',
      'image_1920',
      'image_128',
      'company_id',
      'partner_id',
    ];

    dynamic res;
    try {
      res = await _readUser(userId, [
        ...coreFields,
        if (_hasJobTitleField) 'job_title',
        if (_hasWorkPhoneField) 'work_phone',
        if (_hasUserMobilePhoneField) 'mobile_phone',
        if (_hasEmployeeIdField) 'employee_id',
        if (_hasPrivateAddressFields) ..._privateAddressFieldNames,
      ]);
    } catch (e) {
      /// `fields_get` (in `_probeHrFields`) only confirms these fields
      /// EXIST on `res.users` — it says nothing about whether THIS user
      /// can actually read their values, since job_title/work_phone/
      /// private_* are related fields backed by `hr.employee` and still
      /// enforce that model's own field-level ACL on read. Retry once
      /// with just the guaranteed-safe core fields instead of failing the
      /// whole profile over one field this account can't see, and
      /// remember not to request the optional ones again for this
      /// account.
      final askedForHr =
          _hasJobTitleField ||
          _hasWorkPhoneField ||
          _hasEmployeeIdField ||
          _hasPrivateAddressFields;
      if (!askedForHr || e is AccountChangedException || isConnectionError(e)) {
        rethrow;
      }
      _hasJobTitleField = false;
      _hasWorkPhoneField = false;
      _hasUserMobilePhoneField = false;
      _hasEmployeeIdField = false;
      _hasPrivateAddressFields = false;
      _jobTitleWritableViaUsers = false;
      await _store(_cacheKeyHrFields, _hrFieldsSnapshot());
      res = await _readUser(userId, coreFields);
    }

    if (res is! List || res.isEmpty) {
      throw Exception('Your user could not be read');
    }
    final data = Map<String, dynamic>.from(res.first as Map);

    /// Prefer the HR employee's job_title (what the Employees app
    /// actually shows) over the generic Contacts function, but only
    /// when it has a real value — otherwise keep the Contacts value so
    /// a never-set employee field doesn't blank out an existing
    /// Contact value.
    final jobTitle = _val(data['job_title']);
    if (jobTitle != null) data['function'] = jobTitle;

    final mobileFieldName = await _getPartnerMobileFieldName();
    final contact = await _readContact(data['partner_id'], mobileFieldName);
    data['phone'] = _val(data['work_phone']) ?? contact?['phone'];

    /// The Employee's Work Mobile wins where it has a value, and is the
    /// only source at all on servers whose `res.partner` has no mobile
    /// field (Odoo 19+).
    data['mobile'] =
        _val(data['mobile_phone']) ?? _val(contact?[mobileFieldName]) ?? '';
    data.addAll(chooseProfileAddress(user: data, contact: contact));
    return data;
  }

  Future<dynamic> _readUser(int userId, List<String> fields) =>
      OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [userId],
          fields,
        ],
        'kwargs': {},
      });

  /// The user's contact, or null when Odoo won't show it to them: the rest of
  /// the profile is still worth showing then.
  Future<Map<String, dynamic>?> _readContact(
    Object? partner,
    String? mobileFieldName,
  ) async {
    if (partner is! List || partner.isEmpty) return null;
    try {
      final rows = await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'read',
        'args': [
          [partner.first],
        ],
        'kwargs': {
          'fields': ['phone', ...profileAddressFields, ?mobileFieldName],
        },
      });
      return rows is List && rows.isNotEmpty
          ? Map<String, dynamic>.from(rows.first as Map)
          : null;
    } catch (e) {
      if (e is AccountChangedException || isConnectionError(e)) rethrow;
      return null;
    }
  }

  bool _countriesError = false;
  bool get countriesError => _countriesError;
  bool _statesError = false;
  bool get statesError => _statesError;

  Future<void> loadCountries() async {
    final owner = _owner;
    _isLoadingCountries = true;
    _countriesError = false;
    notifyListeners();

    try {
      final countries = await fetchCountries();
      if (_owner != owner) return;
      _countries = countries;
    } catch (_) {
      if (_owner == owner) _countriesError = true;
    } finally {
      if (_owner == owner) {
        _isLoadingCountries = false;
        notifyListeners();
      }
    }
  }

  Future<List<Map<String, dynamic>>> fetchCountries() async {
    final result = await OdooSessionManager.callKwWithCompany({
      'model': 'res.country',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'fields': ['id', 'name', 'code'],
        'order': 'name ASC',
      },
    });
    return result is List ? result.cast<Map<String, dynamic>>() : [];
  }

  /// Loads the states of [countryId], unless they are there already. The ones
  /// of another country are never shown for it.
  Future<void> loadStates(int countryId) async {
    if (_statesCountryId == countryId && !_statesError) return;
    _statesCountryId = countryId;
    _states = [];
    _isLoadingStates = true;
    _statesError = false;
    notifyListeners();

    try {
      final states = await fetchStates(countryId);
      if (_statesCountryId != countryId) return;
      _states = states;
    } catch (_) {
      if (_statesCountryId == countryId) _statesError = true;
    } finally {
      if (_statesCountryId == countryId) {
        _isLoadingStates = false;
        notifyListeners();
      }
    }
  }

  Future<List<Map<String, dynamic>>> fetchStates(int countryId) async {
    final result = await OdooSessionManager.callKwWithCompany({
      'model': 'res.country.state',
      'method': 'search_read',
      'args': [
        [
          ['country_id', '=', countryId],
        ],
      ],
      'kwargs': {
        'fields': ['id', 'name', 'code'],
        'order': 'name ASC',
      },
    });
    return result is List ? result.cast<Map<String, dynamic>>() : [];
  }

  /// Whether the address was read, so that it is known which one an edit
  /// belongs to.
  bool get canEditAddress => _fetched?[addressSource] != null;

  /// Saves [changes]: only what the user edited, by the name [userData] has it
  /// under. A country or state is given as `[id, name]`, `false` when emptied.
  ///
  /// Without a connection they are kept, shown, and sent once there is one.
  /// Throws [AccountChangedException] when the user switched accounts.
  Future<ProfileSaveResult> save(Map<String, dynamic> changes) =>
      _inOrder(() async {
        final session = await OdooSessionManager.getCurrentSession();
        if (session == null) throw AccountChangedException();
        await _restore(session);
        final owner = accountIdentity(session);

        final wanted = {
          ...changes,
          if (changes.keys.any(profileAddressFields.contains))
            addressSource: _fetched?[addressSource],
        };
        final result = _hasInternet
            ? await _send(wanted, owner)
            : (ProfileSaveResult()..waiting.addAll(wanted));
        if (_owner != owner) throw AccountChangedException();

        if (result.waiting.isNotEmpty) {
          _queue.addAll(result.waiting);
          await _store(_cacheKeyPending, _queue);
          _retryLater();
        }
        _show();
        if (result.saved.isNotEmpty) await fetchUserProfile();
        return result;
      });

  Future<T> _inOrder<T>(Future<T> Function() action) {
    final result = _last.then((_) => action());
    _last = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Sends [changes] to Odoo as [owner], each on its own, so that one Odoo
  /// refuses does not hold back the others.
  Future<ProfileSaveResult> _send(
    Map<String, dynamic> changes,
    String owner,
  ) async {
    final result = ProfileSaveResult();
    for (final change in profileChangeGroups(changes)) {
      /// The connection is gone: the rest waits too.
      if (result.waiting.isNotEmpty) {
        result.waiting.addAll(change);
        continue;
      }
      try {
        await _sendChange(change, owner);
      } on AccountChangedException {
        rethrow;
      } catch (e) {
        if (isConnectionError(e)) {
          result.waiting.addAll(change);
        } else {
          result.refused.add(
            ProfileRefusal(
              change,
              OdooErrorText.message(e),
              byOdoo: e is OdooException,
            ),
          );
        }
        continue;
      }
      result.saved.addAll(change);
      if (_owner != owner) throw AccountChangedException();
      _fetched = {...?_fetched, ...change};
      if (change.keys.any(_queue.containsKey)) {
        _dequeue(change);
        await _store(_cacheKeyPending, _queue);
      }
    }
    return result;
  }

  void _dequeue(Map<String, dynamic> change) {
    _queue.removeWhere(
      (field, _) => field != addressSource && change.containsKey(field),
    );

    /// Still needed while another part of the address waits.
    if (!_queue.keys.any(profileAddressFields.contains)) {
      _queue.remove(addressSource);
    }
  }

  Future<void> _sendChange(Map<String, dynamic> change, String owner) async {
    /// Not the variant that ignores a failure: without knowing the field, the
    /// number would be left out and still count as saved.
    if (change.containsKey('mobile')) await _resolvePartnerMobileFieldName();

    final writes = profileWritesFor(
      change,
      profile: _fetched ?? const {},
      jobTitleWritable: _jobTitleWritableViaUsers,
      contactMobileField: _mobileFieldName,
    );
    if (writes.isEmpty) throw Exception('This can\'t be changed from here');

    for (final write in writes) {
      try {
        await _write(write, owner);
      } catch (e) {
        /// Odoo has the value where the profile shows it from. The copy on the
        /// other record is a bonus for users who may write it.
        if (!write.isCopy || e is AccountChangedException) rethrow;
      }
    }
  }

  Future<void> _write(ProfileWrite write, String owner) async {
    final session = await OdooSessionManager.getCurrentSession();
    if (session == null || accountIdentity(session) != owner) {
      throw AccountChangedException();
    }
    final record = switch (write.model) {
      'res.users' => session.userId,
      'res.partner' => _idOf('partner_id'),
      _ => _idOf('employee_id'),
    };
    if (record == null) {
      throw Exception('Your profile is not loaded. Refresh it and try again');
    }
    await OdooSessionManager.callKwWithCompany({
      'model': write.model,
      'method': 'write',
      'args': [
        [record],
        write.values,
      ],
      'kwargs': {},
    }).timeout(_writeTimeout);
  }

  /// The id of the record a relation of the user points to.
  int? _idOf(String relation) {
    final value = _fetched?[relation];
    return value is List && value.isNotEmpty ? value.first as int? : null;
  }

  /// The company the user's contact belongs to (`parent_id`), or null when it
  /// has none. Throws when it could not be read.
  Future<Map<String, dynamic>?> loadRelatedCompany() async {
    final partnerId = _idOf('partner_id');
    if (partnerId == null) return null;

    final res = await OdooSessionManager.callKwWithCompany({
      'model': 'res.partner',
      'method': 'read',
      'args': [
        [partnerId],
      ],
      'kwargs': {
        'fields': ['parent_id'],
      },
    });
    final parent = res is List && res.isNotEmpty
        ? (res.first as Map)['parent_id']
        : null;
    if (parent is! List || parent.length < 2) return null;
    return {'id': parent[0], 'name': parent[1]?.toString()};
  }

  /// The first companies among the contacts with [text] in their name.
  Future<List<Map<String, dynamic>>> searchCompanies(String text) async {
    final res = await OdooSessionManager.callKwWithCompany({
      'model': 'res.partner',
      'method': 'search_read',
      'args': [
        [
          ['is_company', '=', true],
          if (text.isNotEmpty) ['name', 'ilike', text],
        ],
      ],
      'kwargs': {
        'fields': ['id', 'name'],
        'limit': 20,
        'order': 'name asc',
      },
    });
    return (res as List).cast<Map<String, dynamic>>();
  }

  /// Update the related company (parent_id) for the user's partner. Throws
  /// when Odoo did not accept it.
  Future<void> updateRelatedCompany(int companyId) async {
    final owner = _owner;
    if (owner == null) throw AccountChangedException();
    await _write(ProfileWrite('res.partner', {'parent_id': companyId}), owner);
    await fetchUserProfile();
  }

  /// Format address fields into a single display string
  String formatAddress(Map<String, dynamic> data) {
    final parts = [
      if (data['street'] != null &&
          data['street'].toString().isNotEmpty &&
          data['street'].toString().toLowerCase() != 'false')
        data['street'],
      if (data['street2'] != null &&
          data['street2'].toString().isNotEmpty &&
          data['street2'].toString().toLowerCase() != 'false')
        data['street2'],
      if (data['city'] != null &&
          data['city'].toString().isNotEmpty &&
          data['city'].toString().toLowerCase() != 'false')
        data['city'],
      if (data['state_id'] is List &&
          data['state_id'].length > 1 &&
          data['state_id'][1] != null &&
          data['state_id'][1].toString().isNotEmpty &&
          data['state_id'][1].toString().toLowerCase() != 'false')
        data['state_id'][1],
      if (data['zip'] != null &&
          data['zip'].toString().isNotEmpty &&
          data['zip'].toString().toLowerCase() != 'false')
        data['zip'],
      if (data['country_id'] is List &&
          data['country_id'].length > 1 &&
          data['country_id'][1] != null &&
          data['country_id'][1].toString().isNotEmpty &&
          data['country_id'][1].toString().toLowerCase() != 'false')
        data['country_id'][1],
    ];
    return parts.isNotEmpty ? parts.join(', ') : 'No address set';
  }

  @override
  void dispose() {
    _owner = null;
    _fetches++;
    _retry?.cancel();
    _internetSub?.cancel();
    _serverSub?.cancel();
    super.dispose();
  }

  /// Forgets everything of the account that was signed in: its profile, its
  /// changes that were never sent, and what is known about its server.
  void resetState() {
    /// Drops the answer of a load that is still running for that account.
    _fetches++;
    _owner = null;
    _restored = null;
    _isLoading = true;
    _fetched = null;
    _error = null;
    _isConnectivityFailure = false;
    _countries = [];
    _isLoadingCountries = false;
    _countriesError = false;
    _states = [];
    _statesCountryId = null;
    _isLoadingStates = false;
    _statesError = false;

    /// A new map: the old one may still be in use by a send that is running.
    _queue = {};
    _retry?.cancel();
    _retry = null;

    /// Whether `res.partner.mobile` exists is a per-server fact (it's gone
    /// in Odoo 19), so it must be re-probed for the incoming account.
    resetMobileFieldDetection();

    /// Same reasoning for HR's job_title/work_phone — HR may be installed
    /// on one account's database and not another's.
    resetHrFieldDetection();

    /// The incoming account may be on a different Odoo version entirely.
    _serverMajorVersion = null;
    _show();
  }

  /// Whether changes made offline still have to be sent.
  bool get hasPendingUpdates => _queue.isNotEmpty;

  /// Sends the changes made offline. Those Odoo refuses are dropped, and the
  /// user is told why; without a connection all of them stay. Returns whether
  /// Odoo has accepted everything there was to send.
  Future<bool> processPendingUpdates() => _inOrder(() async {
    _retry?.cancel();
    final owner = _owner;
    if (owner == null || _queue.isEmpty) return true;
    try {
      final result = await _send(Map.of(_queue), owner);
      if (_owner != owner) return false;

      final refused = result.refused.where((r) => r.byOdoo).toList();
      for (final refusal in refused) {
        _dequeue(refusal.change);
      }
      await _store(_cacheKeyPending, _queue);
      if (refused.isNotEmpty) _tellRefused(describeRefusals(refused));
      _retryLater();
      if (result.saved.isNotEmpty || refused.isNotEmpty) {
        await fetchUserProfile();
      }
      _show();
      return result.refused.isEmpty && result.waiting.isEmpty;
    } on AccountChangedException {
      return false;
    }
  });

  /// Tries again in a while: a request can fail without the connection ever
  /// counting as lost, and nothing would announce its return then.
  void _retryLater() {
    _retry?.cancel();
    if (_queue.isEmpty || _owner == null || !_hasInternet) return;
    _retry = Timer(_retryDelay, processPendingUpdates);
  }

  /// The user may be anywhere in the app by now.
  void _tellRefused(String reasons) {
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    CustomSnackbar.showFailure(
      context,
      title: 'Odoo did not accept a profile change',
      message: reasons,
    );
  }
}
