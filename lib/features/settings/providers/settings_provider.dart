import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/connectivity_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/session_service.dart';
import '../../../shared/services/account_identity.dart';

/// A currency as Odoo defines it, and how its amounts are written.
class OdooCurrency {
  const OdooCurrency({
    required this.id,
    required this.name,
    required this.fullName,
    required this.symbol,
    required this.symbolAfter,
    required this.decimals,
  });

  /// Reads a `res.currency` row, or one stored by [toJson].
  factory OdooCurrency.fromJson(Map<String, dynamic> json) {
    String text(String key) => json[key] is String ? json[key] as String : '';
    final name = text('name');
    return OdooCurrency(
      id: json['id'] is int ? json['id'] as int : 0,
      name: name,
      fullName: text('full_name').isEmpty ? name : text('full_name'),
      symbol: text('symbol').isEmpty ? name : text('symbol'),
      symbolAfter: json['position'] != 'before',
      decimals: json['decimal_places'] is int
          ? json['decimal_places'] as int
          : 2,
    );
  }

  final int id;

  /// The three-letter code, such as `EUR`.
  final String name;
  final String fullName;
  final String symbol;

  /// Whether Odoo writes the symbol behind the amount.
  final bool symbolAfter;
  final int decimals;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'full_name': fullName,
    'symbol': symbol,
    'position': symbolAfter ? 'after' : 'before',
    'decimal_places': decimals,
  };

  /// [amount] with the symbol on the side Odoo puts it: "$ 12.50", "12.50 €".
  String format(num amount) {
    final digits = amount.toStringAsFixed(decimals);
    return symbolAfter ? '$digits $symbol' : '$symbol $digits';
  }
}

/// The currency costs are shown in: the one of the company the user works in.
///
/// Follows the session by itself, so it is read again at sign-in, after an
/// account switch and after a company switch.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider() {
    SessionService.instance.addListener(_follow);
    _serverSub = ConnectivityService.instance.onServerChanged.listen((up) {
      if (up) _follow();
    });
    _follow();
  }

  static const String _cacheKey = 'company_currency';

  StreamSubscription<bool>? _serverSub;

  /// The account and company the currency belongs to.
  String? _owner;
  bool _loaded = false;
  bool _isLoading = false;
  OdooCurrency? _companyCurrency;
  Map<int, OdooCurrency> _currencies = {};

  /// The active company's currency, null until it is known.
  OdooCurrency? get companyCurrency => _companyCurrency;
  bool get isLoadingCurrency => _isLoading;

  /// The active company's currency symbol, empty until it is known: no symbol
  /// is better than a wrong one.
  String get selectedCurrencySymbol => _companyCurrency?.symbol ?? '';

  /// [amount] in the currency of the record it comes from.
  ///
  /// [currency] is the record's `currency_id` the way Odoo returns it
  /// (`[id, name]`), its id or its code. Without one, the active company's
  /// currency is used.
  String formatAmount(num amount, {Object? currency}) {
    final id = currency is List && currency.isNotEmpty
        ? currency.first
        : currency;
    final code = currency is List && currency.length > 1
        ? currency[1]
        : currency;

    final known =
        _currencies[id] ??
        _currencies.values.where((c) => c.name == code).firstOrNull;
    if (known != null) return known.format(amount);

    final own = _companyCurrency;
    final isOwn = own != null && (own.id == id || own.name == code);
    final hasCode = code is String && RegExp(r'^[A-Z]{3}$').hasMatch(code);
    if (hasCode && !isOwn) return '${amount.toStringAsFixed(2)} $code';
    return own?.format(amount) ?? amount.toStringAsFixed(2);
  }

  /// Reads the currency again, e.g. after it was changed in Odoo. False when
  /// Odoo could not be asked; what was known before then stays.
  Future<bool> refreshCurrency() async {
    _loaded = false;
    await _follow();
    return _loaded;
  }

  /// Loads the currency when it isn't the active company's one yet.
  Future<void> _follow() async {
    final session = SessionService.instance.currentSession;
    final companyId = session?.companyId ?? 0;
    final owner = session == null || companyId <= 0
        ? null
        : '${accountIdentity(session)}::$companyId';

    if (owner != _owner) {
      _owner = owner;
      _loaded = false;
      _isLoading = false;
      _companyCurrency = null;
      _currencies = {};
      notifyListeners();
    }
    if (owner == null || _loaded || _isLoading) return;

    _isLoading = true;
    try {
      if (_companyCurrency == null) await _showStored(owner);
      final currencies = await _fetchCurrencies();
      final id = await _fetchCompanyCurrencyId(companyId);
      if (_owner != owner) return;
      _currencies = currencies;
      _companyCurrency = currencies[id] ?? _companyCurrency;
      _loaded = true;
      await _store(owner);
    } catch (_) {
      // Kept as it was; asked again when the server is back.
    } finally {
      if (_owner == owner) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<int?> _fetchCompanyCurrencyId(int companyId) async {
    final rows = await OdooSessionManager.callKwWithCompany({
      'model': 'res.company',
      'method': 'read',
      'args': [
        [companyId],
      ],
      'kwargs': {
        'fields': ['currency_id'],
      },
    });
    if (rows is! List || rows.isEmpty) return null;
    final value = (rows.first as Map)['currency_id'];
    return value is List && value.isNotEmpty ? value.first as int? : null;
  }

  /// Every currency, archived ones too: an old record may still be in one.
  Future<Map<int, OdooCurrency>> _fetchCurrencies() async {
    final rows = await OdooSessionManager.callKwWithCompany({
      'model': 'res.currency',
      'method': 'search_read',
      'args': [[]],
      'kwargs': {
        'fields': ['name', 'full_name', 'symbol', 'position', 'decimal_places'],
        'context': {'active_test': false},
      },
    });
    return {
      if (rows is List)
        for (final row in rows)
          (row as Map)['id'] as int: OdooCurrency.fromJson(
            Map<String, dynamic>.from(row),
          ),
    };
  }

  /// Shows the currency last read for [owner], for a start without a network.
  Future<void> _showStored(String owner) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_cacheKey);
      if (stored == null) return;
      final map = jsonDecode(stored) as Map<String, dynamic>;
      if (map['owner'] != owner || _owner != owner) return;
      _companyCurrency = OdooCurrency.fromJson(
        map['currency'] as Map<String, dynamic>,
      );
      notifyListeners();
    } catch (_) {
      // Unreadable: Odoo is asked next.
    }
  }

  Future<void> _store(String owner) async {
    final currency = _companyCurrency;
    if (currency == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cacheKey,
      jsonEncode({'owner': owner, 'currency': currency.toJson()}),
    );
  }

  @override
  void dispose() {
    _owner = null;
    SessionService.instance.removeListener(_follow);
    _serverSub?.cancel();
    super.dispose();
  }
}
