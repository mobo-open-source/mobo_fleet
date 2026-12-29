import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/add_service_fuel/add_service_fuel_log_provider.dart';
import 'package:mobo_projects/models/model_add_log_drivers_list.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart';

import '../../helpers/fake_odoo.dart';

void main() {
  const model = 'fleet.vehicle.log.services';
  late FakeOdoo odoo;
  late AddServiceFuelLogProvider provider;

  /// Whether the server has Odoo's module that links drivers to employees.
  var hasHrFleet = false;

  Map<String, dynamic> log(int id) => {
    'id': id,
    'date': '2026-03-01',
    'description': 'Tyres $id',
    'service_type_id': [4, 'Tyre change'],
    'vehicle_id': [5, 'Opel/Astra/1-AAA-1'],
    'odometer': 12000.0,
    'purchaser_id': [7, 'Driver'],
    'purchaser_employee_id': [70, 'Driver'],
    'vendor_id': false,
    'notes': false,
    'amount': 80.0,
    'state': 'new',
  };

  VehicleItem vehicle({Object driver = false, Object employee = false}) =>
      ModelVehicleList.fromJson([
        {
          'id': 6,
          'license_plate': '2-BBB-2',
          'model_id': [3, 'Corsa'],
          'driver_id': driver,
          'driver_employee_id': employee,
        },
      ]).records.single;

  Map<String, dynamic> written() =>
      Map<String, dynamic>.from(odoo.callsTo(model, 'write').single.args[1]);

  setUp(() async {
    hasHrFleet = false;
    odoo = await FakeOdoo.start(version: '18.0');
    odoo
      ..on(
        model,
        'fields_get',
        (_) => {
          'date': {'type': 'date'},
        },
      )
      ..on(
        'fleet.vehicle',
        'fields_get',
        (_) => {
          if (hasHrFleet) 'driver_employee_id': {'type': 'many2one'},
        },
      )
      ..on(model, 'read', (call) => [log((call.args[0] as List).first)])
      ..on(model, 'write', (_) => true)
      ..on(model, 'create', (_) => 31);
    provider = AddServiceFuelLogProvider();
  });

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  group('the odometer reading', () {
    test('is not sent again when something else is edited', () async {
      await provider.fetchServiceLogDetails(8);
      provider.costController.text = '95,50';
      expect(await provider.updateServiceLog(), isTrue);
      expect(written(), {'amount': 95.5});
    });

    test('is sent once it is changed', () async {
      await provider.fetchServiceLogDetails(8);
      provider.odometerController.text = '12500';
      expect(await provider.updateServiceLog(), isTrue);
      expect(written(), {'odometer': 12500.0});
    });

    test("can't be emptied, which Odoo refuses", () async {
      await provider.fetchServiceLogDetails(8);
      provider.odometerController.clear();
      expect(await provider.updateServiceLog(), isFalse);
      expect(provider.saveErrorMessage, startsWith('Odometer Value'));
      expect(odoo.callsTo(model, 'write'), isEmpty);
    });
  });

  test('an unreadable cost is refused and nothing is sent', () async {
    await provider.fetchServiceLogDetails(8);
    provider.costController.text = '1,250';
    expect(await provider.updateServiceLog(), isFalse);
    expect(provider.saveErrorMessage, contains('can mean'));
    expect(odoo.callsTo(model, 'write'), isEmpty);
    expect(provider.costController.text, '1,250');
  });

  test("a refusal shows Odoo's reason and keeps the form", () async {
    await provider.fetchServiceLogDetails(8);
    odoo.on(model, 'write', (_) => throw const OdooRefusal('Log is locked'));
    provider.costController.text = '95';
    expect(await provider.updateServiceLog(), isFalse);
    expect(provider.saveErrorMessage, 'Log is locked.');
    expect(provider.logId, 8);
    expect(provider.costController.text, '95');
  });

  test('a slow answer for the log opened before is dropped', () async {
    /// Connects first, which may take a while.
    await provider.fetchServiceLogDetails(9);
    odoo.calls.clear();

    final slow = Completer<List<Map<String, dynamic>>>();
    odoo.on(model, 'read', (call) {
      final id = (call.args[0] as List).first as int;
      return id == 8 ? slow.future : [log(id)];
    });
    final first = provider.fetchServiceLogDetails(8);
    await waitUntil(() => odoo.callsTo(model, 'read').isNotEmpty);

    provider.resetFieldForm();
    await provider.fetchServiceLogDetails(9);
    slow.complete([log(8)]);
    await first;

    expect(provider.logId, 9);
    expect(provider.descriptionController.text, 'Tyres 9');
  });

  group('the driver', () {
    test('goes along with another vehicle', () async {
      hasHrFleet = true;
      await provider.fetchServiceLogDetails(8);
      provider.selectVehicle(
        vehicle(driver: [11, 'Other driver'], employee: [110, 'Other driver']),
      );
      expect(await provider.updateServiceLog(), isTrue);
      expect(written(), {
        'vehicle_id': 6,
        'purchaser_id': 11,
        'purchaser_employee_id': 110,
      });
    });

    test('is emptied by a vehicle that has none', () async {
      await provider.fetchServiceLogDetails(8);
      provider.selectVehicle(vehicle());
      expect(provider.driverController.text, '');
      expect(await provider.updateServiceLog(), isTrue);
      expect(written(), {'vehicle_id': 6, 'purchaser_id': false});
    });

    test("another one doesn't keep the first one's employee", () async {
      hasHrFleet = true;
      await provider.fetchServiceLogDetails(8);
      provider.selectDriver(
        DriverItem(id: 12, name: 'Third', phone: '', email: ''),
      );
      expect(await provider.updateServiceLog(), isTrue);
      expect(written(), {'purchaser_id': 12, 'purchaser_employee_id': false});
    });

    test('that was typed but not chosen is refused', () async {
      await provider.fetchServiceLogDetails(8);
      provider.driverController.text = 'Somebody';
      expect(await provider.updateServiceLog(), isFalse);
      expect(provider.saveErrorMessage, startsWith('Driver'));
      expect(odoo.callsTo(model, 'write'), isEmpty);
    });
  });

  test(
    'a new log uses date_from on Odoo 20 and sends no empty odometer',
    () async {
      odoo.on(
        model,
        'fields_get',
        (_) => {
          'date_from': {'type': 'date'},
        },
      );
      provider
        ..selectVehicle(vehicle(driver: [11, 'Other driver']))
        ..setSelectedDate(DateTime(2024, 2, 3));
      odoo.on('fleet.service.type', 'create', (_) => 44);
      await provider.createAndSelectServiceType('Tyre change');
      expect(await provider.createServiceLog(), isTrue);

      final values = odoo.callsTo(model, 'create').single.args.first as Map;
      expect(values['date_from'], '2024-02-03');
      expect(values, isNot(contains('date')));
      expect(values, isNot(contains('odometer')));
      expect(values['service_type_id'], 44);
      expect(values['purchaser_id'], 11);
    },
  );
}
