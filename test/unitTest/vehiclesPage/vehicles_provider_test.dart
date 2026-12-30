import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/vehicles/vehicles_provider.dart';

import '../../helpers/fake_odoo.dart';

void main() {
  late FakeOdoo odoo;
  late VehiclesProvider provider;

  Map<String, dynamic> vehicle(int id) => {
    'id': id,
    'image_128': false,
    'license_plate': 'PLATE-$id',
    'model_id': [3, 'Astra'],
    'category_id': false,
    'state_id': false,
    'driver_id': false,
    'future_driver_id': false,
    'tag_ids': <int>[],
    'vehicle_type': 'car',
    'active': true,
  };

  setUp(() async {
    odoo = await FakeOdoo.start();
    odoo
      ..on('fleet.vehicle', 'search_count', (_) => 90)
      ..on(
        'fleet.vehicle',
        'search_read',
        (call) => [vehicle((call.kwargs['offset'] as int) + 1)],
      );
    provider = VehiclesProvider();
  });

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  List<dynamic> lastDomain() =>
      odoo.callsTo('fleet.vehicle', 'search_read').last.domain;

  test('search and filters apply together, and stay after a refresh', () async {
    provider.toggleFilter('Car');
    await provider.applyVehicleTypeFilter();
    await provider.searchFilteredVehicles('astra');

    final both = lastDomain();
    expect(both.first, '&');
    expect('$both', allOf(contains('astra'), contains('vehicle_type')));

    await provider.refreshVehicles();
    expect(lastDomain(), both);
  });

  test('a saved vehicle brings the list up to date on the same page', () async {
    provider.toggleFilter('Car');
    await provider.applyVehicleTypeFilter();
    await provider.nextPage();
    final domain = lastDomain();

    odoo.on('fleet.vehicle', 'search_count', (_) => 91);
    await provider.reloadPage();
    expect(provider.currentPage, 1);
    expect(provider.totalCount, 91);
    expect(lastDomain(), domain);
  });

  test('a list that became shorter goes to its last page', () async {
    await provider.fetchVehiclesPageData();
    await provider.nextPage();
    await provider.nextPage();
    expect(provider.currentPage, 2);

    odoo.on('fleet.vehicle', 'search_count', (_) => 41);
    await provider.reloadPage();
    expect(provider.currentPage, 1);
    expect(provider.filteredVehicles.single.id, 41);
  });

  test('a failed first load says so and is tried again', () async {
    odoo.on(
      'fleet.vehicle',
      'search_count',
      (_) => throw const OdooRefusal('Try later'),
    );
    await provider.fetchVehiclesPageData();
    expect(provider.loadError, contains('Try later'));
    expect(provider.isLoading, isFalse);

    odoo.on('fleet.vehicle', 'search_count', (_) => 1);
    await provider.fetchVehiclesPageData();
    expect(provider.loadError, isNull);
    expect(provider.filteredVehicles, hasLength(1));
  });

  test('a failed page change stays on its page', () async {
    await provider.fetchVehiclesPageData();
    odoo.on(
      'fleet.vehicle',
      'search_read',
      (_) => throw const OdooRefusal('Try later'),
    );
    await provider.nextPage();
    expect(provider.currentPage, 0);
    expect(provider.loadError, contains('Try later'));
  });

  test('a late answer to an earlier search is dropped', () async {
    final slow = Completer<void>();
    odoo.on('fleet.vehicle', 'search_count', (call) async {
      final isFirst = '${call.args}'.contains('first');
      if (isFirst) await slow.future;
      return isFirst ? 1 : 2;
    });
    final first = provider.searchFilteredVehicles('first');
    await waitUntil(
      () => odoo.callsTo('fleet.vehicle', 'search_count').isNotEmpty,
    );
    await provider.searchFilteredVehicles('second');
    slow.complete();
    await first;
    expect(provider.totalCount, 2);
  });

  test('switching accounts while the list loads leaves nothing of the old '
      'account and loads the new one', () async {
    final slow = Completer<void>();
    odoo.on('fleet.vehicle', 'search_count', (_) async {
      await slow.future;
      return 90;
    });
    final loading = provider.fetchVehiclesPageData();
    await waitUntil(
      () => odoo.callsTo('fleet.vehicle', 'search_count').isNotEmpty,
    );
    await odoo.signIn(userId: 7);
    provider.clearOnLogout();
    slow.complete();
    await loading;
    expect(provider.filteredVehicles, isEmpty);
    expect(provider.loadError, isNull);
    expect(provider.hasLoadedOnce, isFalse);

    odoo.on('fleet.vehicle', 'search_count', (_) => 1);
    await provider.fetchVehiclesPageData();
    expect(provider.filteredVehicles, hasLength(1));
  });
}
