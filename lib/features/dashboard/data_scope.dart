import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/shared/services/account_identity.dart';

/// Names the account and the companies the records on screen belong to, or
/// null without a session.
///
/// Figures and lists that failed to refresh may stay on screen, but only
/// while this is still the same.
Future<String?> currentDataScope() async {
  final session = await OdooSessionManager.getCurrentSession();
  if (session == null) return null;
  final companies = await OdooSessionManager.getSelectedAllowedCompanyIds();
  return '${accountIdentity(session)}::${session.companyId}'
      '::${companies.join(',')}';
}
