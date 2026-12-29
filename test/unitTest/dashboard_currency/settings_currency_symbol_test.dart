import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/core/services/session_service.dart';
import 'package:mobo_projects/features/settings/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_odoo.dart';

/// Costs are shown in the currency Odoo has for them, never in a guessed one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('there is no symbol until the currency is known', () {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider();
    addTearDown(settings.dispose);

    expect(settings.companyCurrency, isNull);
    expect(settings.selectedCurrencySymbol, '');
    expect(settings.formatAmount(12.5), '12.50');
    expect(settings.formatAmount(12.5, currency: [3, 'EUR']), '12.50 EUR');
  });

  test(
    'the currency follows the active company, and each record its own',
    () async {
      final odoo = await FakeOdoo.start();
      addTearDown(odoo.stop);
      odoo
        ..on(
          'res.currency',
          'search_read',
          (_) => [
            {
              'id': 1,
              'name': 'EUR',
              'full_name': 'Euro',
              'symbol': '€',
              'position': 'after',
              'decimal_places': 2,
            },
            {
              'id': 2,
              'name': 'JPY',
              'full_name': false,
              'symbol': '¥',
              'position': 'before',
              'decimal_places': 0,
            },
          ],
        )
        ..on(
          'res.company',
          'read',
          (call) => [
            {
              'id': call.args[0][0],
              'currency_id': call.args[0][0] == 1 ? [1, 'EUR'] : [2, 'JPY'],
            },
          ],
        );
      await SessionService.instance.initialize();
      final settings = SettingsProvider();
      addTearDown(settings.dispose);

      await waitUntil(() => settings.companyCurrency != null);
      expect(settings.selectedCurrencySymbol, '€');
      expect(settings.formatAmount(12.5), '12.50 €');
      expect(settings.formatAmount(1200, currency: [2, 'JPY']), '¥ 1200');

      await OdooSessionManager.updateCompanySelection(
        companyId: 2,
        allowedCompanyIds: [2, 1],
      );
      await waitUntil(() => settings.companyCurrency?.name == 'JPY');
      expect(settings.formatAmount(1200), '¥ 1200');
      expect(settings.formatAmount(12.5, currency: 1), '12.50 €');
    },
  );
}
