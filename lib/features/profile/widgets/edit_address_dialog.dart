import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/exceptions/app_exceptions.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/odoo_error_text.dart';
import '../../../shared/widgets/forms/custom_dropdown_field.dart';
import '../../../shared/widgets/forms/custom_text_field.dart';
import '../providers/profile_provider.dart';

/// Edits the user's address. Stays open, with what was typed, until the address
/// is saved; closes with the [ProfileSaveResult].
class EditAddressDialog extends StatefulWidget {
  const EditAddressDialog({super.key, required this.address});

  /// The profile as it was when the dialog opened.
  final Map<String, dynamic> address;

  @override
  State<EditAddressDialog> createState() => _EditAddressDialogState();
}

class _EditAddressDialogState extends State<EditAddressDialog> {
  late final ProfileProvider _provider;

  late final Map<String, TextEditingController> _texts = {
    for (final field in const ['street', 'street2', 'city', 'zip'])
      field: TextEditingController(
        text: _provider.normalizeForEdit(widget.address[field]),
      ),
  };

  /// The chosen country and state, as `[id, name]`.
  late List<dynamic>? _country = _relation(widget.address['country_id']);
  late List<dynamic>? _state = _relation(widget.address['state_id']);

  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _provider = context.read<ProfileProvider>();

    /// After this frame: the screens listening to the provider can't rebuild
    /// while this one is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_provider.countries.isEmpty && !_provider.isLoadingCountries) {
        _provider.loadCountries();
      }
      _loadStates();
    });
  }

  @override
  void dispose() {
    for (final controller in _texts.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Odoo sends `false` for an empty relation.
  List<dynamic>? _relation(Object? value) =>
      value is List && value.length > 1 ? value : null;

  void _loadStates() {
    final country = _country;
    if (country != null) _provider.loadStates(country.first as int);
  }

  /// Only what is different from the address the dialog opened with.
  Map<String, dynamic> _changes() {
    final before = widget.address;
    return {
      for (final text in _texts.entries)
        if (text.value.text.trim() !=
            _provider.normalizeForEdit(before[text.key]))
          text.key: text.value.text.trim(),
      if (_country?.first != _relation(before['country_id'])?.first)
        'country_id': _country ?? false,
      if (_state?.first != _relation(before['state_id'])?.first)
        'state_id': _state ?? false,
    };
  }

  Future<void> _save() async {
    if (_texts['street']!.text.trim().isEmpty) {
      setState(() => _error = 'Street address is required');
      return;
    }
    final changes = _changes();
    if (changes.isEmpty) {
      Navigator.pop(context);
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });
    String? error;
    try {
      final result = await _provider.save(changes);
      if (!mounted) return;
      if (result.refused.isEmpty) {
        Navigator.pop(context, result);
        return;
      }
      error = result.refused.first.reason;
    } on AccountChangedException {
      if (mounted) Navigator.pop(context);
      return;
    } catch (e) {
      error = OdooErrorText.message(e);
    }
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<ProfileProvider>();

    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        backgroundColor: isDark ? Colors.grey[850] : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Edit Address',
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CustomTextField(
                  controller: _texts['street']!,
                  labelText: 'Street Address',
                  hintText: 'Enter street address',
                  isDark: isDark,
                  isRequired: true,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'This field is required'
                      : null,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _texts['street2']!,
                  labelText: 'Street Address 2',
                  hintText: 'Apartment, suite, etc. (optional)',
                  isDark: isDark,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _texts['city']!,
                  labelText: 'City',
                  hintText: 'Enter city',
                  isDark: isDark,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _texts['zip']!,
                  labelText: 'ZIP Code',
                  hintText: 'Enter ZIP code',
                  isDark: isDark,
                ),
                const SizedBox(height: 16),
                _dropdown(
                  label: 'Country',
                  hint: 'Select Country',
                  isDark: isDark,
                  isRequired: true,
                  isLoading: provider.isLoadingCountries,
                  options: provider.countries,
                  selected: _country,
                  onChanged: (country) {
                    setState(() {
                      _country = country;
                      _state = null;
                    });
                    _loadStates();
                  },
                ),
                if (provider.countriesError)
                  _retry("Couldn't load countries.", provider.loadCountries),
                const SizedBox(height: 16),
                _dropdown(
                  label: 'State/Province',
                  hint: _country == null
                      ? 'Select country first'
                      : 'Select State/Province',
                  isDark: isDark,
                  isLoading: _country != null && provider.isLoadingStates,
                  options: _country == null ? const [] : provider.states,
                  selected: _state,
                  onChanged: _country == null
                      ? null
                      : (state) => setState(() => _state = state),
                ),
                if (_country != null && provider.statesError)
                  _retry("Couldn't load states.", _loadStates),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: StatusColors.red,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: isDark ? Colors.grey[400] : Colors.grey[700],
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Cancel',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          ElevatedButton(
            onPressed: _isSaving ? null : _save,
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).primaryColor,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              _isSaving ? 'Saving...' : 'Save',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _retry(String message, VoidCallback onRetry) => Row(
    children: [
      Expanded(
        child: Text(
          message,
          style: const TextStyle(color: StatusColors.red, fontSize: 12),
        ),
      ),
      TextButton(onPressed: onRetry, child: const Text('Retry')),
    ],
  );

  /// Lists [options], and [selected] as well when they don't have it, such as
  /// when they could not be loaded.
  Widget _dropdown({
    required String label,
    required String hint,
    required bool isDark,
    required bool isLoading,
    required List<Map<String, dynamic>> options,
    required List<dynamic>? selected,
    required ValueChanged<List<dynamic>?>? onChanged,
    bool isRequired = false,
  }) {
    final names = <String, List<dynamic>>{
      if (!isLoading)
        for (final option in options)
          '${option['id']}': [option['id'], '${option['name']}'],
      if (selected != null) '${selected.first}': selected,
    };

    return CustomDropdownField(
      value: selected == null ? null : '${selected.first}',
      labelText: label,
      hintText: isLoading ? 'Loading...' : hint,
      isDark: isDark,
      isRequired: isRequired,
      items: [
        DropdownMenuItem<String>(
          value: null,
          child: Text(
            isLoading ? 'Loading...' : hint,
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        ),
        for (final entry in names.entries)
          DropdownMenuItem<String>(
            value: entry.key,
            child: Text('${entry.value.last}'),
          ),
      ],
      onChanged: isLoading || onChanged == null || _isSaving
          ? null
          : (id) => onChanged(names[id]),
    );
  }
}
