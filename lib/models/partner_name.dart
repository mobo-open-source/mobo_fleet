/// A contact's name from whichever name field was read, or null when Odoo
/// returned `false` for it.
String? partnerName(Map<String, dynamic> json) {
  for (final field in const ['complete_name', 'display_name', 'name']) {
    final value = json[field];
    if (value is String && value.trim().isNotEmpty) return value;
  }
  return null;
}
