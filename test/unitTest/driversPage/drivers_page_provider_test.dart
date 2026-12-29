import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/drivers/add_driver_provider.dart';
import 'package:mobo_projects/features/drivers/drivers_page_provider.dart';

import '../../helpers/fake_odoo.dart';

void main() {
  late FakeOdoo odoo;
  late DriversPageProvider provider;

  Map<String, dynamic> partner(int id) => {
    'id': id,
    'avatar_128': false,
    'complete_name': 'Driver $id',
    'phone': false,
    'email': false,
    'city': false,
    'country_id': false,
    'commercial_partner_id': [id, 'Driver $id'],
  };

  setUp(() async {
    odoo = await FakeOdoo.start();
    odoo
      ..on(
        'res.partner',
        'fields_get',
        (_) => {
          'complete_name': {'type': 'char'},
        },
      )
      ..on(
        'fleet.vehicle',
        'search_read',
        (_) => [
          {
            'id': 1,
            'driver_id': [5, 'Alex'],
            'future_driver_id': false,
          },
        ],
      )
      ..on(
        'fleet.vehicle',
        'fields_get',
        (_) => {
          'driver_id': {'type': 'many2one'},
        },
      )
      ..on('fleet.vehicle.assignation.log', 'search_read', (_) => [])
      ..on('res.partner.category', 'search', (_) => [])
      ..on('res.partner', 'search_count', (_) => 90)
      ..on(
        'res.partner',
        'search_read',
        (call) => [partner((call.kwargs['offset'] as int) + 1)],
      );
    provider = DriversPageProvider();
  });

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  int firstShown() => provider.modelDriverLists!.records.first.id;

  test('the page number only moves with its drivers', () async {
    await provider.fetchDrivers();
    await provider.nextPage();
    expect(provider.currentPage, 1);
    expect(firstShown(), 41);

    odoo.on(
      'res.partner',
      'search_read',
      (_) => throw const OdooRefusal('Try later'),
    );
    await provider.nextPage();
    expect(provider.currentPage, 1);
    expect(provider.loadError, contains('Try later'));
    expect(provider.isPageChanging, isFalse);
  });

  test('a lost connection is an error, not an empty list', () async {
    odoo.on(
      'fleet.vehicle',
      'search_read',
      (_) => throw const ConnectionDrop(),
    );
    await provider.fetchDrivers();
    expect(provider.loadError, isNotNull);
    expect(provider.isLoading, isFalse);

    odoo.on(
      'fleet.vehicle',
      'search_read',
      (_) => [
        {
          'id': 1,
          'driver_id': [5, 'Alex'],
          'future_driver_id': false,
        },
      ],
    );
    await provider.fetchDrivers();
    expect(provider.loadError, isNull);
    expect(firstShown(), 1);
  });

  test('a late answer to an earlier search is dropped', () async {
    final slow = Completer<void>();
    odoo.on('res.partner', 'search_count', (call) async {
      final isFirst = '${call.args}'.contains('first');
      if (isFirst) await slow.future;
      return isFirst ? 1 : 2;
    });
    provider.updateDriverSearch('first');
    await waitUntil(
      () => odoo.callsTo('res.partner', 'search_count').isNotEmpty,
    );
    provider.updateDriverSearch('second');
    await waitUntil(() => !provider.isLoading);
    expect(provider.totalCount, 2);

    slow.complete();
    await waitUntil(
      () => odoo.callsTo('res.partner', 'search_read').length == 2,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(provider.totalCount, 2);
  });

  group('the page of a driver', () {
    test('shows the vehicles they have and the ones they had', () async {
      odoo
        ..on(
          'fleet.vehicle',
          'search_read',
          (_) => [
            {
              'id': 1,
              'license_plate': 'NOW-1',
              'model_id': [3, 'Astra'],
              'driver_id': [5, 'Alex'],
            },
          ],
        )
        ..on(
          'fleet.vehicle.assignation.log',
          'search_read',
          (_) => [
            {
              'id': 8,
              'vehicle_id': [2, 'Corsa'],
              'driver_id': [5, 'Alex'],
              'date_start': '2023-01-01',
              'date_end': '2023-06-01',
            },
          ],
        );
      await provider.fetchDriverDetails(5);

      expect(provider.driverDetailsError, isNull);
      expect(provider.modelFleetDashboardVehicleData!.records, hasLength(1));
      expect(provider.modelDrivingHistory!.records.single.vehicleId?.id, 2);
      expect(odoo.callsTo('fleet.vehicle', 'search_read').single.domain, [
        ['driver_id', '=', 5],
      ]);
    });

    test('a failed load leaves nothing of the driver before', () async {
      await provider.fetchDriverDetails(5);
      odoo.on(
        'fleet.vehicle',
        'search_read',
        (_) => throw const OdooRefusal('Try later'),
      );
      await provider.fetchDriverDetails(6);

      expect(provider.driverDetailsError, contains('Try later'));
      expect(provider.modelFleetDashboardVehicleData, isNull);
      expect(provider.isDriverDetailsLoading, isFalse);
    });
  });

  test('a vehicle history that fails to load says so', () async {
    odoo.on(
      'fleet.vehicle.assignation.log',
      'search_read',
      (_) => throw const OdooRefusal('Try later'),
    );
    await provider.fetchVehicleDrivingHistory(vehicleId: 1);
    expect(provider.drivingHistoryError, contains('Try later'));
    expect(provider.drivingHistory, isEmpty);
    expect(provider.isDrivingHistoryLoading, isFalse);
  });

  test('a new driver gets the Driver tag this database already has', () async {
    odoo
      ..on(
        'res.partner.category',
        'search',
        (call) => '${call.args}'.contains('name') ? [4] : [],
      )
      ..on('res.partner', 'create', (_) => 50);
    final adding = AddDriverProvider();
    addTearDown(adding.dispose);
    adding.nameController.text = 'Sam';

    expect(await adding.createDriver(), isTrue);
    final values = odoo.callsTo('res.partner', 'create').single.args.first;
    expect((values as Map)['category_id'], [
      [4, 4],
    ]);
    expect(odoo.callsTo('res.partner.category', 'create'), isEmpty);
  });
}
