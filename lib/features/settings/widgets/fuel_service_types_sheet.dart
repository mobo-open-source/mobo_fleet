import 'package:flutter/material.dart';

import '../../../core/services/fleet_fuel_types.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/theme/app_theme.dart';

/// Lets an admin nominate which `fleet.service.type` records the app should
/// treat as fuel.
///
/// Needed because Odoo itself no longer distinguishes fuel from any other
/// service — see [FleetFuelTypes]. Odoo's own `Refueling` type is always
/// treated as fuel and is shown here locked on, so the list explains itself
/// on a demo database; everything else is the admin's call.
///
/// Returns `true` when the selection was saved, so the caller knows to refresh
/// anything derived from it.
Future<bool> showFuelServiceTypesSheet(BuildContext context) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _FuelServiceTypesSheet(),
  );
  return result ?? false;
}

/// Lets a fleet manager choose which service types count as fuel.
class _FuelServiceTypesSheet extends StatefulWidget {
  const _FuelServiceTypesSheet();

  @override
  State<_FuelServiceTypesSheet> createState() => _FuelServiceTypesSheetState();
}

class _FuelServiceTypesSheetState extends State<_FuelServiceTypesSheet> {
  List<Map<String, dynamic>> _types = const [];
  Set<int> _selected = <int>{};

  /// Odoo's built-in Refueling type, when this database has it. Always counted
  /// as fuel, so it is rendered checked and non-interactive rather than
  /// letting the admin uncheck something the resolver will re-add anyway.
  int? _defaultId;

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_loading || _error != null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final response = await OdooSessionManager.callKwWithCompany({
        'model': 'fleet.service.type',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['category', '=', 'service'],
          ],
          'fields': ['id', 'name'],
          'order': 'name asc',
          'limit': 200,
        },
      });

      final custom = await FleetFuelTypes.customIds();
      final resolved = await FleetFuelTypes.ids();

      /// Whatever [FleetFuelTypes] resolves beyond the admin's own picks is
      /// the built-in default.
      final defaults = resolved.toSet().difference(custom.toSet());

      if (!mounted) return;
      setState(() {
        _types = (response as List).cast<Map<String, dynamic>>();
        _selected = custom.toSet();
        _defaultId = defaults.isEmpty ? null : defaults.first;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load service types.';
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await FleetFuelTypes.setCustomIds(_selected.toList());
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.8,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.grey[50],
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.lg),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          /// Drag handle
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[700] : Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fuel Service Types',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : AppTheme.dark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Odoo has no fuel category, so pick the service types this '
                  'fleet uses for refuelling. They are shown on the Fuel tab '
                  'and as Fuel Cost, and excluded from Service.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),

          Flexible(child: _buildBody(isDark)),

          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              12 + MediaQuery.of(context).viewPadding.bottom,
            ),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primaryColor,
                        side: const BorderSide(
                          color: AppTheme.primaryColor,
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                      ),

                      /// Saving after a failed load would persist an empty
                      /// selection over the admin's real one.
                      onPressed: (_saving || _loading || _error != null)
                          ? null
                          : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text(
                              'Save',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(bool isDark) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(
            color: AppTheme.primaryColor,
            strokeWidth: 2,
          ),
        ),
      );
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _load,
              child: const Text(
                'Retry',
                style: TextStyle(
                  color: AppTheme.primaryColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_types.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        child: Text(
          'This database has no service-category types yet. Create one in '
          'Odoo under Fleet > Configuration > Service Types.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      itemCount: _types.length,
      itemBuilder: (context, index) {
        final type = _types[index];
        final int id = type['id'] as int;
        final bool isDefault = id == _defaultId;
        final bool checked = isDefault || _selected.contains(id);

        return InkWell(
          onTap: isDefault
              ? null
              : () => setState(() {
                  if (!_selected.remove(id)) _selected.add(id);
                }),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                /// Square checkbox per the app's multi-select convention, not
                /// the round Material one.
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: checked ? AppTheme.primaryColor : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                    border: Border.all(
                      color: AppTheme.primaryColor,
                      width: 1.5,
                    ),
                  ),
                  child: checked
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    type['name']?.toString() ?? '-',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                if (isDefault)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.15)
                          : StatusColors.green.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.badge),
                    ),
                    child: Text(
                      'Odoo default',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.1,
                        color: isDark ? Colors.white : StatusColors.green,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
