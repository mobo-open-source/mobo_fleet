import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/add_contracts/fetched_fleet_drivers.dart';
import 'package:mobo_projects/features/add_odometer/add_odometer_log_provider.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';

import '../../helpers/fake_odoo.dart';

void main() {
  const model = 'fleet.vehicle.odometer';
  late FakeOdoo odoo;
  late AddOdometerLogProvider provider;

  Map<String, dynamic> reading(int id) => {
    'id': id,
    'vehicle_id': [5, 'Opel/Astra/1-AAA-1'],
    'date': '2026-03-01',
    'value': 12000.0,
    'driver_id': [7, 'Driver'],
  };

  VehicleItem vehicle(int id, {Object driver = false}) =>
      ModelVehicleList.fromJson([
        {
          'id': id,
          'license_plate': '2-BBB-2',
          'model_id': [3, 'Corsa'],
          'driver_id': driver,
        },
      ]).records.single;

  /// Odoo 19 stores the driver with the reading; before, the field passes on
  /// the vehicle's own driver.
  Future<void> serverStoresDriver(bool store) async {
    odoo.on(
      model,
      'fields_get',
      (_) => {
        'driver_id': {'store': store},
      },
    );
    await provider.checkDriverField();
  }

  Map<String, dynamic> created() =>
      Map<String, dynamic>.from(odoo.callsTo(model, 'create').single.args[0]);
  Map<String, dynamic> written() =>
      Map<String, dynamic>.from(odoo.callsTo(model, 'write').single.args[1]);

  setUp(() async {
    odoo = await FakeOdoo.start();
    odoo
      ..on(model, 'read', (call) => [reading((call.args[0] as List).first)])
      ..on(model, 'write', (_) => true)
      ..on(model, 'create', (_) => 31);
    provider = AddOdometerLogProvider();
  });

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  group('creating', () {
    test('fails when no required fields are provided', () async {
      expect(await provider.createOdometerLog(), isFalse);
      expect(provider.saveErrorMessage, isNotEmpty);
      expect(odoo.calls, isEmpty);
    });

    test('fails when a vehicle is selected, but no date', () async {
      provider.selectVehicle(vehicle(6));
      expect(await provider.createOdometerLog(), isFalse);
      expect(provider.saveErrorMessage, contains('date'));
      expect(odoo.calls, isEmpty);
    });

    test('fails when a date is selected, but no vehicle', () async {
      provider.setSelectedDate(DateTime(2025, 1, 1));
      expect(await provider.createOdometerLog(), isFalse);
      expect(provider.saveErrorMessage, contains('vehicle'));
      expect(odoo.calls, isEmpty);
    });

    test('succeeds with only the required fields', () async {
      provider
        ..selectVehicle(vehicle(6))
        ..setSelectedDate(DateTime(2025, 1, 1));
      expect(await provider.createOdometerLog(), isTrue);
      expect(created(), {'vehicle_id': 6, 'date': '2025-01-01'});
    });

    test('succeeds with all fields filled', () async {
      await serverStoresDriver(true);
      provider
        ..selectVehicle(vehicle(6))
        ..selectDriver(Record(id: 22, completeName: 'Driver'))
        ..setSelectedDate(DateTime(2025, 3, 15));
      provider.odometerController.text = '12.345,5';
      expect(await provider.createOdometerLog(), isTrue);
      expect(created(), {
        'vehicle_id': 6,
        'date': '2025-03-15',
        'value': 12345.5,
        'driver_id': 22,
      });
    });

    test('an unreadable value is refused, not saved as 0', () async {
      provider
        ..selectVehicle(vehicle(6))
        ..setSelectedDate(DateTime(2025, 1, 1));
      provider.odometerController.text = '12a';
      expect(await provider.createOdometerLog(), isFalse);
      expect(provider.saveErrorMessage, startsWith('Odometer Value'));
      expect(odoo.calls, isEmpty);
    });

    test('a second tap while saving does nothing', () async {
      final answer = Completer<int>();
      odoo.on(model, 'create', (_) => answer.future);
      provider
        ..selectVehicle(vehicle(6))
        ..setSelectedDate(DateTime(2025, 4, 1));
      final first = provider.createOdometerLog();
      expect(await provider.createOdometerLog(), isFalse);
      answer.complete(31);
      expect(await first, isTrue);
      expect(odoo.callsTo(model, 'create'), hasLength(1));
    });
  });

  group("the reading's driver", () {
    test('is never sent when it is the driver of the vehicle', () async {
      await serverStoresDriver(false);
      expect(provider.canChooseDriver, isFalse);
      provider
        ..selectVehicle(vehicle(6, driver: [11, 'Other driver']))
        ..setSelectedDate(DateTime(2025, 1, 1));
      expect(await provider.createOdometerLog(), isTrue);
      expect(created(), isNot(contains('driver_id')));

      await provider.fetchOdometerLogDetails(8);
      provider.selectVehicle(vehicle(6, driver: [11, 'Other driver']));
      expect(await provider.updateOdometerLog(), isTrue);
      expect(written(), {'vehicle_id': 6});
    });

    test("is not sent when the server didn't say", () async {
      odoo.on(model, 'fields_get', (_) => throw const ConnectionDrop());
      await provider.checkDriverField();
      await provider.fetchOdometerLogDetails(8);
      provider.selectVehicle(vehicle(6, driver: [11, 'Other driver']));
      expect(await provider.updateOdometerLog(), isTrue);
      expect(written(), {'vehicle_id': 6});
    });

    test('goes along with another vehicle since Odoo 19', () async {
      await serverStoresDriver(true);
      await provider.fetchOdometerLogDetails(8);
      provider.selectVehicle(vehicle(6, driver: [11, 'Other driver']));
      expect(await provider.updateOdometerLog(), isTrue);
      expect(written(), {'vehicle_id': 6, 'driver_id': 11});
    });
  });

  test('editing sends the changed field only', () async {
    await serverStoresDriver(true);
    await provider.fetchOdometerLogDetails(8);
    provider.odometerController.text = '12500';
    expect(await provider.updateOdometerLog(), isTrue);
    expect(written(), {'value': 12500.0});
  });

  test("a refusal shows Odoo's reason and keeps the form", () async {
    await provider.fetchOdometerLogDetails(8);
    odoo.on(model, 'write', (_) => throw const OdooRefusal('Log is locked'));
    provider.odometerController.text = '12500';
    expect(await provider.updateOdometerLog(), isFalse);
    expect(provider.saveErrorMessage, 'Log is locked.');
    expect(provider.odometerController.text, '12500');
  });

  test('a slow answer for the log opened before is dropped', () async {
    /// Connects first, which may take a while.
    await provider.fetchOdometerLogDetails(9);
    odoo.calls.clear();

    final slow = Completer<List<Map<String, dynamic>>>();
    odoo.on(model, 'read', (call) {
      final id = (call.args[0] as List).first as int;
      return id == 8 ? slow.future : [reading(id)];
    });
    final first = provider.fetchOdometerLogDetails(8);
    await waitUntil(() => odoo.callsTo(model, 'read').isNotEmpty);

    provider.resetData();
    await provider.fetchOdometerLogDetails(9);
    slow.complete([reading(8)]);
    await first;
    expect(provider.logId, 9);
    expect(provider.isLoadingDetails, isFalse);
  });

  test('contacts are read by their display name on Odoo 16', () async {
    odoo
      ..on(
        'res.partner',
        'fields_get',
        (_) => {
          'name': {'type': 'char'},
          'display_name': {'type': 'char'},
        },
      )
      ..on(
        'res.partner',
        'search_read',
        (_) => [
          {'id': 3, 'display_name': 'Garage, Ann', 'email': false},
        ],
      );
    final found = await provider.searchDrivers('ann');
    expect(found.single.completeName, 'Garage, Ann');
    final call = odoo.callsTo('res.partner', 'search_read').single;
    expect(call.kwargs['fields'], isNot(contains('complete_name')));
    expect('${call.args}', isNot(contains('complete_name')));
  });
}
