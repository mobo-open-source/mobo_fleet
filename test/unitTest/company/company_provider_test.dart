import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/features/company/providers/company_provider.dart';

import '../../helpers/fake_odoo.dart';

/// Switching company: only what Odoo accepts, and only for the account that
/// asked for it.
void main() {
  late FakeOdoo odoo;
  late CompanyProvider provider;

  setUp(() async {
    odoo = await FakeOdoo.start();
    odoo
      ..on(
        'res.users',
        'read',
        (_) => [
          {
            'id': 2,
            'company_id': [1, 'Brussels'],
            'company_ids': [1, 2],
          },
        ],
      )
      ..on(
        'res.company',
        'search_read',
        (_) => [
          {'id': 1, 'name': 'Brussels'},
          {'id': 2, 'name': 'Paris'},
        ],
      )
      ..on('res.users', 'write', (_) => true);
    provider = CompanyProvider();
    await provider.initialize();
    expect(provider.error, isNull);
    expect(provider.selectedCompanyId, 1);
  });

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  Future<int?> requestsGoTo() => OdooSessionManager.getSelectedCompanyId();

  test('an accepted switch is used for the requests after it', () async {
    expect(await provider.switchCompany(2), isTrue);
    expect(provider.selectedCompanyId, 2);
    expect(provider.selectedAllowedCompanyIds.first, 2);
    expect(await requestsGoTo(), 2);
  });

  test('a refused switch keeps the old company, and says why', () async {
    odoo.on(
      'res.users',
      'write',
      (_) => throw const OdooRefusal('Company Paris is closed'),
    );
    expect(await provider.switchCompany(2), isFalse);
    expect(provider.error, 'Company Paris is closed.');
    expect(provider.selectedCompanyId, 1);
    expect(await requestsGoTo(), 1);

    /// Nor is it tried again behind the user's back.
    await provider.initialize();
    expect(odoo.callsTo('res.users', 'write'), hasLength(1));
    expect(provider.selectedCompanyId, 1);
  });

  group('a switch without a connection', () {
    setUp(() async {
      odoo.on('res.users', 'write', (_) => throw const ConnectionDrop());
      expect(await provider.switchCompany(2), isTrue);
      expect(provider.selectedCompanyId, 2);
    });

    test('is sent to Odoo at the next start', () async {
      final sent = <Object?>[];
      odoo.on('res.users', 'write', (call) {
        sent.add(call.args);
        return true;
      });
      await provider.initialize();
      await provider.initialize();
      expect(sent, [
        [
          [2],
          {'company_id': 2},
        ],
      ]);
    });

    test('goes back when Odoo refuses it after all', () async {
      odoo.on(
        'res.users',
        'write',
        (_) => throw const OdooRefusal('Company Paris is closed'),
      );
      await provider.initialize();
      expect(provider.selectedCompanyId, 1);
      expect(provider.error, 'Company Paris is closed.');
      expect(await requestsGoTo(), 1);
    });

    test('is never sent for another account', () async {
      final sent = <Object?>[];
      odoo.on('res.users', 'write', (call) {
        sent.add(call.args);
        return true;
      });
      await OdooSessionManager.clearAccountScopedState();
      await odoo.signIn(userId: 3);
      provider.reset();
      expect(provider.companies, isEmpty);
      expect(provider.selectedCompanyId, isNull);

      await provider.initialize();
      expect(sent, isEmpty);
      expect(provider.selectedCompanyId, 1);
    });
  });

  test('a failed load says so instead of showing no companies', () async {
    odoo.on(
      'res.users',
      'read',
      (_) => throw const OdooRefusal('Something is wrong here'),
    );
    await provider.initialize();
    expect(provider.error, 'Something is wrong here.');
    expect(provider.companies, hasLength(2));
  });
}
