import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/activity/activity_page.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';
import 'package:mobo_projects/features/admin_permissioncheck/fleet_permission_provider.dart';
import 'package:mobo_projects/features/settings/providers/settings_provider.dart';
import 'package:mobo_projects/models/model_activity_contract_log.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contracts that are on screen already, with whatever the last load said.
class _ContractsProvider extends ActivityPageProvider {
  _ContractsProvider(this.error, List<Map<String, dynamic>> rows) {
    selectedActivityIndex = 3;
    modelActivityContractLog = ModelActivityContractLog.fromJson(rows);
  }

  String? error;
  int refreshes = 0;

  @override
  String? get contractError => error;

  @override
  bool get showContractShimmer => false;

  @override
  Future<void> onRefresh() async => refreshes++;
}

void main() {
  Map<String, dynamic> contract(int id, double cost, String frequency) => {
    'id': id,
    'name': 'Contract $id',
    'start_date': '2026-01-01',
    'expiration_date': '2026-12-31',
    'vehicle_id': [5, 'Opel/Astra/1-AAA-1'],
    'insurer_id': [9, 'Vendor'],
    'purchaser_id': false,
    'cost_generated': cost,
    'cost_frequency': frequency,
    'currency_id': [2, 'EUR'],
    'state': 'open',
  };

  Future<void> pump(WidgetTester tester, ActivityPageProvider provider) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ActivityPageProvider>.value(value: provider),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ChangeNotifierProvider(
            create: (_) => FleetPermissionProvider()..allowAllForTest(),
          ),
        ],
        child: const MaterialApp(
          home: ActivityPage(skipPermissionGate: true, activityTabIndex: 3),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('a failed load says why and can be retried', (tester) async {
    final provider = _ContractsProvider('Cannot reach the server.', []);
    await pump(tester, provider);
    expect(find.text("Couldn't load the contracts"), findsOneWidget);
    expect(find.text('Cannot reach the server.'), findsOneWidget);

    final before = provider.refreshes;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(provider.refreshes, before + 1);
  });

  testWidgets('rows from before are marked as old', (tester) async {
    await pump(
      tester,
      _ContractsProvider('Cannot reach the server.', [
        contract(1, 25, 'yearly'),
      ]),
    );
    expect(
      find.textContaining('These are the logs loaded before.'),
      findsOneWidget,
    );
    expect(find.text('25.00 EUR · Yearly'), findsOneWidget);
  });

  testWidgets('group totals keep yearly and monthly costs apart', (
    tester,
  ) async {
    final provider = _ContractsProvider(null, [
      contract(1, 25, 'yearly'),
      contract(2, 10, 'monthly'),
      contract(3, 15, 'monthly'),
      contract(4, 99, 'no'),
    ])..setContractTotalCountForTest(60);
    provider.setContractGroupBy(ContractGroupBy.vehicle);
    await pump(tester, provider);
    expect(
      find.text('25.00 EUR · Yearly\n25.00 EUR · Monthly'),
      findsOneWidget,
    );
    expect(
      find.text('Groups and totals cover this page only.'),
      findsOneWidget,
    );
  });
}
