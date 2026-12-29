import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/exceptions/app_exceptions.dart';
import '../../../core/models/appsession.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/utils/odoo_error_text.dart';
import '../../../shared/services/account_identity.dart';
import '../../../shared/services/connection_error.dart';

/// The companies the user may work in, and the selected one.
///
/// Companies are kept as raw maps, the way Odoo returns them.
class CompanyProvider extends ChangeNotifier {
  /// A switch Odoo has not been told about yet, and whose it is.
  static const String _pendingKey = 'pending_company_id';
  static const String _pendingOwnerKey = 'pending_company_owner';

  List<Map<String, dynamic>> _companies = [];
  int? _selectedCompanyId;

  /// Multi-company selection for request context (allowed_company_ids)
  List<int> _selectedAllowedCompanyIds = [];
  bool _loading = false;
  bool _switching = false;
  String? _error;

  /// Goes up in [reset]: what was asked for the previous account is dropped.
  int _generation = 0;

  /// Goes up with every new selection, so that a load which started before it
  /// does not put the old one back.
  int _selections = 0;

  List<Map<String, dynamic>> get companies => _companies;
  int? get selectedCompanyId => _selectedCompanyId;
  List<int> get selectedAllowedCompanyIds => _selectedAllowedCompanyIds;
  bool get isLoading => _loading;
  bool get isSwitching => _switching;

  /// Why the last load or switch failed, ready to show.
  String? get error => _error;

  Map<String, dynamic>? get selectedCompany =>
      _companies.where((c) => c['id'] == _selectedCompanyId).firstOrNull;

  /// Forgets the companies of the account that was signed in.
  void reset() {
    _generation++;
    _selections++;
    _companies = [];
    _selectedCompanyId = null;
    _selectedAllowedCompanyIds = [];
    _loading = false;
    _switching = false;
    _error = null;
    notifyListeners();
  }

  /// Changes which companies' records are shown besides the active one's.
  Future<void> setAllowedCompanies(List<int> allowedIds) async {
    final active = _selectedCompanyId;
    if (active == null) return;
    await _select(active, allowedIds);
    notifyListeners();
  }

  /// Loads the companies and picks the active one: a switch that still has to
  /// reach Odoo, else the last one used here, else the user's own in Odoo.
  ///
  /// With [fromServer] what was used here is ignored, and the user is back in
  /// their Odoo company with all of their companies visible.
  Future<void> initialize({bool fromServer = false}) async {
    final generation = _generation;
    final selections = _selections;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null) {
        if (generation == _generation) {
          _companies = [];
          _selectedCompanyId = null;
        }
        return;
      }

      final userRes = await OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [session.userId],
          ['company_id', 'company_ids'],
        ],
        'kwargs': {},
      });

      List<int> companyIds = [];
      int? currentCompanyId;
      if (userRes is List && userRes.isNotEmpty) {
        final row = userRes.first as Map<String, dynamic>;
        final ids = row['company_ids'];
        if (ids is List) companyIds = ids.whereType<int>().toList();
        final current = row['company_id'];
        if (current is List && current.isNotEmpty) {
          currentCompanyId = current.first as int?;
        }
      }

      final companiesRes = companyIds.isEmpty
          ? const []
          : await OdooSessionManager.safeCallKwWithoutCompany({
              'model': 'res.company',
              'method': 'search_read',
              'args': [
                [
                  ['id', 'in', companyIds],
                ],
              ],
              'kwargs': {
                'fields': ['id', 'name'],
                'order': 'name asc',
              },
            });
      final prefs = await SharedPreferences.getInstance();
      if (generation != _generation) return;

      _companies = (companiesRes as List).cast<Map<String, dynamic>>();
      if (selections != _selections) return;
      if (companyIds.isEmpty) {
        _selectedCompanyId = currentCompanyId;
        return;
      }

      if (fromServer) await _clearPending(prefs);
      final pendingId = _pendingOf(session, prefs);
      final savedId = fromServer ? null : prefs.getInt('selected_company_id');
      final savedAllowed = fromServer
          ? const <int>[]
          : (prefs.getStringList('selected_allowed_company_ids') ?? const [])
                .map(int.tryParse)
                .nonNulls
                .where(companyIds.contains)
                .toList();

      final activeId = [pendingId, savedId, currentCompanyId].nonNulls
          .firstWhere(companyIds.contains, orElse: () => companyIds.first);
      await _select(
        activeId,
        savedAllowed.isNotEmpty ? savedAllowed : companyIds,
      );

      if (pendingId != null) {
        await _sendPending(
          session,
          pendingId,
          fallbackId: currentCompanyId ?? companyIds.first,
        );
      }
    } on AccountChangedException {
      // The companies of the new account are loaded for it.
    } catch (e) {
      if (generation == _generation) _error = OdooErrorText.message(e);
    } finally {
      if (generation == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Makes [companyId] the active company, with [allowed] visible besides it.
  ///
  /// False when Odoo did not accept it: everything stays as it was, and
  /// [error] says why. Without a connection the switch counts on this phone,
  /// and Odoo is told at the next [initialize].
  Future<bool> switchCompany(int companyId, {List<int>? allowed}) async {
    if (_selectedCompanyId == companyId) return true;
    final generation = _generation;
    _switching = true;
    _error = null;
    notifyListeners();
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null) {
        _error = 'You are signed out. Please sign in again.';
        return false;
      }
      final prefs = await SharedPreferences.getInstance();
      try {
        await _applyCompanyOnServer(session.userId, companyId);
        await _clearPending(prefs);
      } catch (e) {
        if (!isConnectionError(e)) rethrow;
        await prefs.setInt(_pendingKey, companyId);
        await prefs.setString(_pendingOwnerKey, accountIdentity(session));
      }
      if (generation != _generation) return false;

      await _select(companyId, allowed ?? _selectedAllowedCompanyIds);
      return true;
    } on AccountChangedException {
      return false;
    } catch (e) {
      if (generation == _generation) _error = OdooErrorText.message(e);
      return false;
    } finally {
      if (generation == _generation) {
        _switching = false;
        notifyListeners();
      }
    }
  }

  /// Uses [companyId] from the next request on.
  Future<void> _select(int companyId, List<int> allowed) async {
    _selections++;
    final available = _companies.map((c) => c['id']).toSet();

    /// Active company first — Odoo derives `env.company` (and the `company_id`
    /// of every record created over RPC) from `allowed_company_ids[0]`.
    final ids = OdooSessionManager.orderedAllowedCompanyIds(
      companyId,
      allowed.where(available.contains).toList(),
    );
    _selectedCompanyId = companyId;
    _selectedAllowedCompanyIds = ids;
    await OdooSessionManager.updateCompanySelection(
      companyId: companyId,
      allowedCompanyIds: ids,
    );
  }

  /// Tells Odoo about a switch made without a connection. When it refuses, the
  /// user is back in [fallbackId], the company Odoo has for them.
  Future<void> _sendPending(
    AppSessionData session,
    int companyId, {
    required int fallbackId,
  }) async {
    final generation = _generation;
    final selections = _selections;
    try {
      if (_companies.every((c) => c['id'] != companyId)) {
        throw ValidationException(
          'You no longer have access to the company you selected.',
        );
      }
      await _applyCompanyOnServer(session.userId, companyId);
      await _clearPending(await SharedPreferences.getInstance());
    } catch (e) {
      if (e is AccountChangedException || isConnectionError(e)) return;
      if (generation != _generation || selections != _selections) return;
      await _clearPending(await SharedPreferences.getInstance());
      await _select(fallbackId, _selectedAllowedCompanyIds);
      _error = e is ValidationException ? e.message : OdooErrorText.message(e);
    }
  }

  /// The switch still to be sent for this account. One of another account is
  /// never used: the same ids exist in nearly every database.
  int? _pendingOf(AppSessionData session, SharedPreferences prefs) =>
      prefs.getString(_pendingOwnerKey) == accountIdentity(session)
      ? prefs.getInt(_pendingKey)
      : null;

  Future<void> _clearPending(SharedPreferences prefs) async {
    await prefs.remove(_pendingKey);
    await prefs.remove(_pendingOwnerKey);
  }

  Future<void> _applyCompanyOnServer(int userId, int companyId) =>
      OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'write',
        'args': [
          [userId],
          {'company_id': companyId},
        ],
        'kwargs': {},
      });
}
