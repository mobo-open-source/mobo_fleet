import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:odoo_rpc/odoo_rpc.dart';

/// Records that share one value, added up by Odoo.
class OdooGroup {
  const OdooGroup({required this.key, required this.sum});

  /// The shared value: the id of a linked record, or the first day of a month
  /// as `YYYY-MM-DD`. Null for records without one, and for a plain total.
  final Object? key;

  /// The total of the summed field, 0 when nothing was summed.
  final num sum;
}

/// Totals worked out by Odoo, so that the records behind them don't have to be
/// downloaded.
class OdooGroups {
  const OdooGroups._();

  /// Groups the [model] records matching [domain] by [groupBy] — a many2one
  /// field, or a date field as `field:month` — and adds up [sumField].
  /// Without [groupBy] there is a single group with the total.
  ///
  /// Odoo 19 replaced `read_group` by `formatted_read_group`, and Odoo 20
  /// gave `read_group` other arguments. The version decides which is asked
  /// first; a server that doesn't know it is asked the other way.
  static Future<List<OdooGroup>> read(
    String model,
    List<dynamic> domain, {
    String? groupBy,
    String? sumField,
  }) async {
    final isNew = await OdooSessionManager.getServerMajorVersion() >= 19;
    try {
      return await _read(model, domain, groupBy, sumField, formatted: isNew);
    } on OdooException catch (error) {
      if (!_isUnknownCall.hasMatch(error.toString())) rethrow;
      return _read(model, domain, groupBy, sumField, formatted: !isNew);
    }
  }

  /// The total of [sumField] over the [model] records matching [domain].
  static Future<num> sum(
    String model,
    List<dynamic> domain,
    String sumField,
  ) async {
    final groups = await read(model, domain, sumField: sumField);
    return groups.fold<num>(0, (total, group) => total + group.sum);
  }

  /// How Python words a missing method or an argument it doesn't have.
  static final RegExp _isUnknownCall = RegExp(
    r"unexpected keyword argument|has no attribute|method '[^']*' does not exist",
  );

  static Future<List<OdooGroup>> _read(
    String model,
    List<dynamic> domain,
    String? groupBy,
    String? sumField, {
    required bool formatted,
  }) async {
    final List<dynamic> rows = await OdooSessionManager.callKwWithCompany({
      'model': model,
      'method': formatted ? 'formatted_read_group' : 'read_group',
      'args': [],
      'kwargs': {
        'domain': domain,
        'groupby': [?groupBy],
        if (formatted)
          'aggregates': [if (sumField != null) '$sumField:sum']
        else ...{
          /// Without any field, Odoo 16 would sum up all of them.
          'fields': [sumField == null ? '__count' : '$sumField:sum'],
          'lazy': false,
        },
      },
    });

    return [
      for (final row in rows.cast<Map<String, dynamic>>())
        OdooGroup(
          key: groupBy == null ? null : _key(row, groupBy),
          sum: switch (row[formatted ? '$sumField:sum' : sumField]) {
            final num value => value,
            _ => 0,
          },
        ),
    ];
  }

  /// Both methods return `[value, label]`, except that `read_group` gives a
  /// month as a translated label and its first day under `__range`.
  static Object? _key(Map<String, dynamic> row, String groupBy) {
    final range = row['__range'];
    if (range is Map && range.containsKey(groupBy)) {
      final month = range[groupBy];
      return month is Map ? month['from'] : null;
    }
    final value = row[groupBy];
    return value is List && value.isNotEmpty ? value.first : null;
  }
}
