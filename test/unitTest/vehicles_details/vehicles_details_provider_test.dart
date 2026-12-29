import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:mobo_projects/models/model_fetch_vehicle_category.dart';
import 'package:mobo_projects/models/model_fleet_vehicle_state.dart';
import 'package:mobo_projects/models/model_vehicles_list.dart'
    show VehicleModelItem;

import '../../helpers/fake_odoo.dart';

/// `fleet.vehicle` as Odoo 19 has it, as far as the app uses it.
const _vehicleFields = [
  'display_name', 'state_id', 'model_id', 'license_plate', 'vehicle_type',
  'driver_id', 'future_driver_id', 'manager_id', 'category_id', //
  'next_assignation_date', 'frame_type', 'frame_size', 'electric_assistance',
  'order_date', 'acquisition_date', 'write_off_date', 'vin_sn', 'odometer',
  'odometer_unit', 'location', 'plan_to_change_car', 'plan_to_change_bike',
  'horsepower_tax', 'car_value', 'net_car_value', 'residual_value',
  'model_year', 'seats', 'doors', 'color', 'trailer_hook', 'fuel_type',
  'transmission', 'power', 'vehicle_range', 'co2', 'co2_standard',
  'description', 'tag_ids', 'contract_date_start',
];

Map<String, dynamic> _vehicle(
  int id, [
  Map<String, dynamic> values = const {},
]) => {
  for (final field in _vehicleFields) field: false,
  'id': id,
  'display_name': 'Vehicle $id',
  'model_id': [10 + id, 'Model $id'],
  'license_plate': 'PLATE-$id',
  'vehicle_type': 'car',
  'odometer': 1500.0,
  'odometer_unit': 'kilometers',
  'car_value': 20000.0,
  'net_car_value': 0.0,
  'residual_value': 0.0,
  'horsepower_tax': 0.0,
  'power': 81.5,
  'co2': 0.0,
  'seats': 5,
  'doors': 4,
  'vehicle_range': 0,
  'frame_size': 0.0,
  'tag_ids': <int>[],
  ...values,
};

void main() {
  late FakeOdoo odoo;
  late VehiclesDetailsProvider provider;
  late Map<int, Map<String, dynamic>> vehicles;

  Future<void> start({String version = '19.0', List<String>? fields}) async {
    odoo = await FakeOdoo.start(version: version);
    vehicles = {1: _vehicle(1), 2: _vehicle(2)};
    odoo
      ..on(
        'fleet.vehicle',
        'fields_get',
        (_) => {
          for (final name in fields ?? _vehicleFields) name: {'type': 'char'},
        },
      )
      ..on('fleet.vehicle', 'search_read', (call) {
        final vehicle = vehicles[(call.domain.first as List).last];
        return [if (vehicle != null) vehicle];
      })
      ..on('fleet.vehicle', 'write', (_) => true)
      ..on('fleet.vehicle', 'create', (_) => 77);
    provider = VehiclesDetailsProvider();
  }

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  List<OdooCall> writes() => odoo.callsTo('fleet.vehicle', 'write');
  Map<String, dynamic> created() =>
      odoo.callsTo('fleet.vehicle', 'create').single.args.first
          as Map<String, dynamic>;

  group('editing a vehicle', () {
    setUp(() => start());

    test('sends only what the user changed, to that vehicle', () async {
      await provider.fetchVehicleDetails(1);
      expect(provider.hasUnsavedChanges, isFalse);

      provider.licensePlateController.text = 'NEW-1';
      provider.vehicleDetailsNotes.text = '';
      expect(await provider.updateVehicleDetails(), isTrue);

      expect(writes().single.args, [
        [1],
        {'license_plate': 'NEW-1'},
      ]);
    });

    test('an emptied field is cleared in Odoo', () async {
      vehicles[1] = _vehicle(1, {
        'driver_id': [5, 'Alex'],
        'location': 'Garage',
        'acquisition_date': '2024-03-01',
      });
      await provider.fetchVehicleDetails(1);

      provider.driverController.clear();
      provider.updateDriverSearch('');
      provider.locationController.clear();
      provider.setRegistrationDate(null);
      expect(await provider.updateVehicleDetails(), isTrue);

      expect(writes().single.args.last, {
        'driver_id': false,
        'location': false,
        'acquisition_date': false,
      });
    });

    test('after a failed load nothing of the vehicle before is left, '
        'and nothing can be saved', () async {
      await provider.fetchVehicleDetails(1);
      odoo.on(
        'fleet.vehicle',
        'search_read',
        (_) => throw const OdooRefusal('Try later'),
      );
      await provider.fetchVehicleDetails(2);

      expect(provider.detailsError, contains('Try later'));
      expect(provider.isVehicleLoaded(2), isFalse);
      expect(provider.licensePlateController.text, isEmpty);

      provider.selectVehicle(
        const VehicleModelItem(id: 3, name: 'Other', vehicleType: 'car'),
      );
      provider.licensePlateController.text = 'WRONG';
      expect(await provider.updateVehicleDetails(), isFalse);
      expect(provider.saveErrorMessage, isNotNull);
      expect(writes(), isEmpty);
    });

    test('a vehicle that is gone leaves nothing to save either', () async {
      await provider.fetchVehicleDetails(1);
      await provider.fetchVehicleDetails(9);

      expect(provider.isVehicleLoaded(9), isFalse);
      expect(provider.modelFleetVehicleDetails!.records, isEmpty);
      expect(await provider.updateVehicleDetails(), isFalse);
      expect(writes(), isEmpty);
    });

    test('an archived vehicle can be opened', () async {
      await provider.fetchVehicleDetails(1);
      final call = odoo.callsTo('fleet.vehicle', 'search_read').single;
      expect(call.domain.last, [
        'active',
        'in',
        [true, false],
      ]);
    });

    test('a late answer for the vehicle before is dropped', () async {
      final slow = Completer<void>();
      odoo.on('fleet.vehicle', 'search_read', (call) async {
        final id = (call.domain.first as List).last as int;
        if (id == 1) await slow.future;
        return [vehicles[id]];
      });

      final first = provider.fetchVehicleDetails(1);
      await provider.fetchVehicleDetails(2);
      slow.complete();
      await first;

      expect(provider.licensePlateController.text, 'PLATE-2');
      expect(provider.isVehicleLoaded(2), isTrue);
      expect(provider.isVehicleDetailsLoading, isFalse);
    });

    test('switching tabs keeps what was typed', () async {
      await provider.fetchVehicleDetails(1);
      provider.modelColorController.text = 'Red';
      provider.setSelectedVehicleDetailsLog(2);
      provider.vehicleDetailsNotes.text = 'Check tyres';
      provider.setSelectedVehicleDetailsLog(0);

      expect(await provider.updateVehicleDetails(), isTrue);
      expect(writes().single.args.last, {
        'color': 'Red',
        'description': '<p>Check tyres</p>',
      });
    });

    test('notes nobody touched keep their formatting', () async {
      vehicles[1] = _vehicle(1, {
        'description': '<ul><li><b>May</b></li></ul>',
      });
      await provider.fetchVehicleDetails(1);
      expect(provider.vehicleDetailsNotes.text, '- May');
      expect(provider.notesHtml, '<ul><li><b>May</b></li></ul>');

      provider.licensePlateController.text = 'NEW-1';
      await provider.updateVehicleDetails();
      expect(writes().single.args.last, isNot(contains('description')));
    });

    test('numbers are shown and saved as they are', () async {
      vehicles[1] = _vehicle(1, {
        'vehicle_type': 'bike',
        'frame_size': 52.5,
        'odometer': 1500.0,
      });
      odoo.on(
        'fleet.vehicle',
        'fields_get',
        (_) => {
          for (final name in _vehicleFields)
            name: {'type': 'char', 'selection': <dynamic>[]},
        },
      );
      await provider.fetchVehicleDetails(1);
      expect(provider.lastOdometerController.text, '1500');
      expect(provider.bikeFrameSizeController.text, '52.5');

      provider.lastOdometerController.text = '1600';
      await provider.updateVehicleDetails();
      expect(writes().single.args.last, {'odometer': 1600});
    });

    test('text that is not a number is named, not saved as zero', () async {
      await provider.fetchVehicleDetails(1);
      provider.catalogValueController.text = '.';
      expect(await provider.updateVehicleDetails(), isFalse);
      expect(provider.saveErrorMessage, contains('Catalog Value'));
      expect(writes(), isEmpty);
    });

    test('a driver typed but not chosen is not dropped silently', () async {
      await provider.fetchVehicleDetails(1);
      provider.driverController.text = 'Alex';
      provider.updateDriverSearch('Alex');
      expect(provider.hasUnsavedChanges, isTrue);
      expect(await provider.updateVehicleDetails(), isFalse);
      expect(provider.saveErrorMessage, contains('driver'));
      expect(writes(), isEmpty);
    });

    test('a refused save says why and keeps the form', () async {
      await provider.fetchVehicleDetails(1);
      odoo.on(
        'fleet.vehicle',
        'write',
        (_) => throw const OdooRefusal('The odometer cannot go down'),
      );
      provider.lastOdometerController.text = '10';
      expect(await provider.updateVehicleDetails(), isFalse);
      expect(provider.saveErrorMessage, 'The odometer cannot go down.');
      expect(provider.lastOdometerController.text, '10');
      expect(provider.hasUnsavedChanges, isTrue);
    });

    test('the same change is sent once', () async {
      await provider.fetchVehicleDetails(1);
      provider.lastOdometerController.text = '1600';
      expect(await provider.updateVehicleDetails(), isTrue);
      expect(await provider.updateVehicleDetails(), isTrue);
      expect(writes(), hasLength(1));
    });

    test('a refused stage change says why', () async {
      odoo.on(
        'fleet.vehicle',
        'write',
        (_) => throw const OdooRefusal('Stage is locked'),
      );
      final moved = await provider.updateVehicleState(
        vehicleId: 1,
        newState: VehicleStateItem(id: 4, name: 'Reserve', sequence: 1),
      );
      expect(moved, isFalse);
      expect(provider.stageError, 'Stage is locked.');
    });

    test('signing out empties the form', () async {
      await provider.fetchVehicleDetails(1);
      provider.clearOnLogout();
      expect(provider.licensePlateController.text, isEmpty);
      expect(provider.isVehicleLoaded(1), isFalse);
      expect(provider.hasUnsavedChanges, isFalse);
    });
  });

  group('adding a vehicle', () {
    test('leaves out what was not filled in, so Odoo takes it from the '
        'model', () async {
      await start();
      provider.initializeAddVehicle();
      provider.selectVehicle(
        const VehicleModelItem(id: 12, name: 'Astra', vehicleType: 'car'),
      );
      provider.licensePlateController.text = 'NEW-1';
      expect(await provider.addNewVehicleDetails(), isTrue);

      expect(created(), {'model_id': 12, 'license_plate': 'NEW-1'});
      expect(provider.createdVehicleId, 77);
    });

    test('nothing of the vehicle opened before is carried over', () async {
      await start();
      vehicles[1] = _vehicle(1, {
        'category_id': [4, 'Van'],
        'driver_id': [5, 'Alex'],
      });
      await provider.fetchVehicleDetails(1);
      provider.selectVehicleCategory(
        VehicleCategoryItem(id: 6, sequence: 0, name: 'Truck'),
      );
      provider.initializeAddVehicle();
      provider.selectVehicle(
        const VehicleModelItem(id: 12, name: 'Astra', vehicleType: 'car'),
      );
      await provider.addNewVehicleDetails();

      expect(created(), {'model_id': 12});
    });

    test('the first contract date goes with the vehicle, under the name '
        'this Odoo has', () async {
      await start(
        version: '17.0',
        fields: [
          for (final name in _vehicleFields)
            if (name != 'contract_date_start') name,
          'first_contract_date',
        ],
      );
      provider.initializeAddVehicle();
      provider.selectVehicle(
        const VehicleModelItem(id: 12, name: 'Astra', vehicleType: 'car'),
      );
      provider.firstContractDateController.text = '2024-05-01';
      await provider.addNewVehicleDetails();

      expect(created(), {'model_id': 12, 'first_contract_date': '2024-05-01'});
      expect(writes(), isEmpty);
    });

    test('up to Odoo 18 the other specs of the model come along with the '
        'one that was set', () async {
      await start(version: '17.0');
      odoo
        ..on(
          'fleet.vehicle.model',
          'fields_get',
          (_) => {
            for (final name in [
              'seats',
              'doors',
              'color',
              'model_year',
              'default_fuel_type',
              'transmission',
            ])
              name: {'type': 'char'},
          },
        )
        ..on(
          'fleet.vehicle.model',
          'read',
          (_) => [
            {
              'id': 12,
              'seats': 5,
              'doors': 0,
              'color': 'White',
              'model_year': 2021,
              'default_fuel_type': 'diesel',
              'transmission': false,
            },
          ],
        );
      provider.initializeAddVehicle();
      provider.selectVehicle(
        const VehicleModelItem(id: 12, name: 'Astra', vehicleType: 'car'),
      );
      provider.modelColorController.text = 'Red';
      await provider.addNewVehicleDetails();

      expect(created(), {
        'model_id': 12,
        'color': 'Red',
        'seats': 5,
        'model_year': '2021',
        'fuel_type': 'diesel',
      });
    });

    test('a refused create says why', () async {
      await start();
      odoo.on(
        'fleet.vehicle',
        'create',
        (_) => throw const OdooRefusal('Plate is missing'),
      );
      provider.initializeAddVehicle();
      provider.selectVehicle(
        const VehicleModelItem(id: 12, name: 'Astra', vehicleType: 'car'),
      );
      expect(await provider.addNewVehicleDetails(), isFalse);
      expect(provider.saveErrorMessage, 'Plate is missing.');
      expect(provider.createdVehicleId, isNull);
      expect(provider.isVehiclesDetailsUpdating, isFalse);
    });
  });

  test('Order Date is hidden where Odoo does not have it', () async {
    await start(
      version: '16.0',
      fields: [
        for (final name in _vehicleFields)
          if (name != 'order_date' && name != 'vehicle_range') name,
      ],
    );
    await provider.resolveFieldSupport();
    expect(provider.supportsOrderDate, isFalse);
    expect(provider.supportsVehicleRange, isFalse);
    expect(provider.powerTakesDecimals, isFalse);
  });

  test('a failed search leaves no earlier results on the list', () async {
    await start();
    odoo.on(
      'fleet.vehicle.model',
      'search_read',
      (_) => throw const OdooRefusal('No access'),
    );
    await provider.fetchVehiclesList(query: 'a');
    expect(provider.filteredVehicles, isEmpty);
    expect(provider.vehicleError, isTrue);
  });
}
