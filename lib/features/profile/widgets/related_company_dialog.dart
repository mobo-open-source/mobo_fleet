import 'package:flutter/material.dart';
import '../../../core/exceptions/app_exceptions.dart';
import '../../../core/utils/odoo_error_text.dart';
import '../../../core/utils/remote_search.dart';
import '../../../shared/widgets/forms/dialog_input_decoration.dart';

/// Searches the companies among the contacts. Closes with the chosen one, as
/// Odoo returned it: `id` and `name`.
class RelatedCompanyDialog extends StatefulWidget {
  const RelatedCompanyDialog({
    super.key,
    required this.search,
    this.selectedId,
  });

  /// Finds the companies with a text in their name; all of them for ''.
  final Future<List<Map<String, dynamic>>> Function(String text) search;
  final int? selectedId;

  @override
  State<RelatedCompanyDialog> createState() => _RelatedCompanyDialogState();
}

class _RelatedCompanyDialogState extends State<RelatedCompanyDialog> {
  final TextEditingController _searchController = TextEditingController();
  final RemoteSearch _search = RemoteSearch();

  List<Map<String, dynamic>> _companies = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = _search.begin();
    final text = _searchController.text.trim();
    List<Map<String, dynamic>> companies = [];
    String? error;
    try {
      companies = await widget.search(text);
    } on AccountChangedException {
      return;
    } catch (e) {
      error = OdooErrorText.message(e);
    }

    /// The answer to an older text must not replace the one to a newer text.
    if (!mounted || !_search.isLatest(request)) return;
    setState(() {
      _companies = companies;
      _error = error;
      _isLoading = false;
    });
  }

  void _reload() {
    setState(() => _isLoading = true);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AlertDialog(
      backgroundColor: isDark ? Colors.grey[850] : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        'Select Related Company',
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      ),
      content: SizedBox(
        width: 420,

        /// Scrolls, because the search field and the list don't fit above the
        /// keyboard on a small phone.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _searchController,
                decoration: dialogInputDecoration(
                  isDark: isDark,
                  hintText: 'Search companies...',
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: (_) {
                  /// Drops the answer that is still on its way.
                  _search.begin();
                  if (!_isLoading) setState(() => _isLoading = true);
                  _search.schedule(_load);
                },
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 320,
                width: double.infinity,
                child: _buildResults(isDark),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _buildResults(bool isDark) {
    final primaryColor = Theme.of(context).primaryColor;
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
        ),
      );
    }

    final textStyle = TextStyle(
      color: isDark ? Colors.grey[400] : Colors.grey[600],
    );
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center, style: textStyle),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _reload, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_companies.isEmpty) {
      return Center(child: Text('No companies found', style: textStyle));
    }

    return ListView.separated(
      itemCount: _companies.length,
      separatorBuilder: (_, _) => Divider(
        height: .01,
        thickness: .01,
        color: isDark ? Colors.grey[800] : Colors.grey[200],
      ),
      itemBuilder: (context, i) {
        final company = _companies[i];
        return ListTile(
          dense: true,
          title: Text('${company['name']}'),
          trailing: company['id'] == widget.selectedId
              ? Icon(Icons.check, color: primaryColor, size: 18)
              : null,
          onTap: () => Navigator.of(context).pop(company),
        );
      },
    );
  }
}
