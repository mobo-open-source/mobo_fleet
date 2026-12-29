import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/features/dashboard/dashboard_provider.dart';

import '../../helpers/fake_odoo.dart';

void main() {
  const services = 'fleet.vehicle.log.services';
  const contracts = 'fleet.vehicle.log.contract';
  const report = 'fleet.vehicle.cost.report';
  const refuelling = 9;

  late FakeOdoo odoo;
  late DashboardProvider provider;

  final now = DateTime.now();
  String day(DateTime date) => date.toIso8601String().substring(0, 10);

  /// Answers the way Odoo 19 and 20 do.
  List<Map<String, dynamic>> formatted(OdooCall call) {
    final groupBy = call.kwargs['groupby'] as List;
    if (groupBy.isEmpty) {
      return [
        {'cost:sum': 700.0, 'amount:sum': 700.0},
      ];
    }
    final key = groupBy.single as String;
    if (key == 'driver_id') {
      return [
        {
          key: [7, 'Ann'],
        },
        {
          key: [8, 'Bob'],
        },
      ];
    }
    if (key.endsWith(':month')) {
      return [
        {
          key: [day(DateTime(now.year, now.month, 1)), 'This month'],
          'amount:sum': 150.0,
        },
      ];
    }
    return [
      {
        key: [refuelling, 'Refueling'],
        'amount:sum': 50.0,
      },
      {
        key: [4, 'Tyre change'],
        'amount:sum': 100.0,
      },
    ];
  }

  /// The same figures the way Odoo 16 to 18 answer.
  List<Map<String, dynamic>> classic(OdooCall call) => [
    for (final row in formatted(call))
      {
        for (final entry in row.entries)
          if (entry.key.endsWith(':sum'))
            entry.key.split(':').first: entry.value
          else if (entry.key.endsWith(':month')) ...{
            entry.key: (entry.value as List).last,
            '__range': {
              entry.key: {'from': (entry.value as List).first, 'to': ''},
            },
          } else
            entry.key: entry.value,
      },
  ];

  Future<void> start(String version) async {
    odoo = await FakeOdoo.start(version: version);
    final major = int.parse(version.split('.').first);
    odoo
      ..on(
        services,
        'fields_get',
        (_) => {
          major >= 20 ? 'date_from' : 'date': {'type': 'date'},
        },
      )
      ..on(
        'ir.model.data',
        'check_object_reference',
        (_) => ['fleet.service.type', refuelling],
      )
      ..on('fleet.vehicle', 'search_count', (_) => 3)
      ..on(services, 'search_count', (_) => 2)
      ..on(contracts, 'search_count', (_) => 1)
      ..on(contracts, 'search_read', (_) => []);
    for (final model in ['fleet.vehicle', services, contracts, report]) {
      if (major >= 19) {
        odoo.on(model, 'formatted_read_group', formatted);
      } else {
        odoo.on(model, 'read_group', classic);
      }
    }
    provider = DashboardProvider();
  }

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  for (final version in ['16.0', '18.0', '19.0', '20.0']) {
    test('Odoo $version adds the costs up itself', () async {
      await start(version);
      await provider.fetchDashboardNewData();

      expect(provider.loadError, isNull);
      final data = provider.modelFleetDashboardData!;
      expect(data.quickStats!.activeDrivers, 2);
      expect(data.costOverview!.fuelCost, 50);
      expect(data.costOverview!.serviceAndRepairCost, 100);
      expect(data.costOverview!.contractCost, 700);
      expect(data.costOverview!.month.fleet, 150);
      expect(data.monthlyCostTrend, hasLength(6));
      expect(data.monthlyCostTrend.last.amount, 150);
      expect(data.monthlyCostTrend.first.amount, 0);

      expect(odoo.callsTo(services, 'search_read'), isEmpty);
      for (final call in odoo.callsTo('fleet.vehicle', 'read_group')) {
        expect(call.kwargs['fields'], ['__count']);
      }
      expect(odoo.callsTo('fleet.vehicle', 'search_read'), isEmpty);
    });
  }

  test('a server that reports another version is asked the other way', () async {
    await start('19.0');
    await odoo.signIn(version: '18.0');
    for (final model in ['fleet.vehicle', services, report]) {
      odoo.on(
        model,
        'read_group',
        (_) => throw const OdooRefusal(
          "BaseModel.read_group() got an unexpected keyword argument 'fields'",
        ),
      );
    }
    await provider.fetchDashboardNewData();
    expect(provider.modelFleetDashboardData!.costOverview!.fuelCost, 50);
  });

  test(
    'without access to the report, contracts count up to this month',
    () async {
      await start('20.0');
      odoo
        ..on(
          report,
          'formatted_read_group',
          (_) => throw const OdooRefusal('You are not allowed to access this'),
        )
        ..on(
          contracts,
          'search_read',
          (_) => [
            {
              'id': 1,
              'amount': 0.0,
              'date': false,
              'start_date': day(DateTime(now.year, now.month - 1, 1)),
              'expiration_date': day(DateTime(now.year + 3, now.month, 1)),
              'cost_generated': 10.0,
              'cost_frequency': 'monthly',
            },
          ],
        );
      await provider.fetchDashboardNewData();
      final costs = provider.modelFleetDashboardData!.costOverview!;
      expect(costs.contractCost, 700 + 20);
      expect(costs.month.contract, 10);
    },
  );

  group('a failed load', () {
    test('is an error and is not tried again by itself', () async {
      await start('19.0');
      odoo.on(
        'fleet.vehicle',
        'search_count',
        (_) => throw const OdooRefusal('Database is busy'),
      );
      await provider.fetchDashboardNewData();
      expect(provider.modelFleetDashboardData, isNull);
      expect(provider.loadError, 'Database is busy.');
      expect(provider.isDashboardDataLoading, isFalse);

      odoo.on('fleet.vehicle', 'search_count', (_) => 3);
      await provider.fetchDashboardNewData();
      expect(provider.loadError, isNull);
      expect(provider.modelFleetDashboardData, isNotNull);
    });

    test('keeps the figures of the same company, and says so', () async {
      await start('19.0');
      await provider.fetchDashboardNewData();
      odoo.on(
        'fleet.vehicle',
        'search_count',
        (_) => throw const ConnectionDrop(),
      );
      await provider.fetchDashboardNewData(forceRefresh: true);
      expect(provider.modelFleetDashboardData, isNotNull);
      expect(provider.loadError, isNotNull);
    });

    test('drops the figures of the company before', () async {
      await start('19.0');
      await provider.fetchDashboardNewData();
      await OdooSessionManager.updateCompanySelection(
        companyId: 2,
        allowedCompanyIds: [2],
      );
      odoo.on(
        'fleet.vehicle',
        'search_count',
        (_) => throw const ConnectionDrop(),
      );
      await provider.fetchDashboardNewData(forceRefresh: true);
      expect(provider.modelFleetDashboardData, isNull);
      expect(provider.loadError, isNotNull);
    });

    test('of the fuel types is not shown as no fuel cost', () async {
      await start('19.0');
      odoo.on(
        'ir.model.data',
        'check_object_reference',
        (_) => throw const ConnectionDrop(),
      );
      await provider.fetchDashboardNewData();
      expect(provider.modelFleetDashboardData, isNull);
      expect(provider.loadError, isNotNull);
    });
  });

  test('an answer that arrives after signing out is dropped', () async {
    await start('19.0');

    /// Connects first, which may take a while.
    await provider.loadUser();
    odoo.calls.clear();

    final load = provider.fetchDashboardNewData();
    await waitUntil(() => odoo.calls.isNotEmpty);
    provider.clearOnLogout();
    await load;
    expect(provider.modelFleetDashboardData, isNull);
    expect(provider.loadError, isNull);
    expect(provider.isDashboardDataLoading, isFalse);
  });

  test('costs in another currency are left out, with a note', () async {
    await start('19.0');
    await OdooSessionManager.updateCompanySelection(
      companyId: 1,
      allowedCompanyIds: [1, 2, 3],
    );
    odoo.on(
      'res.company',
      'search_read',
      (_) => [
        {
          'id': 1,
          'currency_id': [1, 'EUR'],
        },
        {
          'id': 2,
          'currency_id': [2, 'USD'],
        },
        {
          'id': 3,
          'currency_id': [1, 'EUR'],
        },
      ],
    );
    await provider.fetchDashboardNewData();
    expect(
      provider.modelFleetDashboardData!.costOverview!.skipsCompanies,
      isTrue,
    );
    for (final model in [services, report]) {
      for (final call in odoo.callsTo(model, 'formatted_read_group')) {
        expect(
          call.domain,
          contains(
            equals([
              'company_id',
              'in',
              [1, 3, false],
            ]),
          ),
        );
      }
    }
  });

  test('the greeting falls back to the name of the sign-in', () async {
    await start('19.0');
    odoo.on('res.users', 'search_read', (_) => throw const ConnectionDrop());
    await provider.loadUser();
    expect(provider.userName, 'Fleet');
    expect(provider.greetings, isNotEmpty);
  });
}
