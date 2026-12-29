import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/activity/activity_page_provider.dart';

import '../../helpers/fake_odoo.dart';

void main() {
  const model = 'fleet.vehicle.log.contract';
  late FakeOdoo odoo;
  late ActivityPageProvider provider;

  Map<String, dynamic> contract(int id) => {
    'id': id,
    'name': 'Contract $id',
    'start_date': '2026-01-01',
    'expiration_date': '2026-12-31',
    'vehicle_id': [5, 'Opel/Astra/1-AAA-1'],
    'insurer_id': false,
    'purchaser_id': false,
    'cost_generated': 25.0,
    'cost_frequency': 'yearly',
    'currency_id': [2, 'EUR'],
    'state': 'open',
  };

  List<int> shown() => [
    ...?provider.modelActivityContractLog?.records.map((row) => row.id),
  ];

  setUp(() async {
    odoo = await FakeOdoo.start();
    odoo
      ..on(model, 'search_count', (_) => 90)
      ..on(
        model,
        'search_read',
        (call) => [contract((call.kwargs['offset'] as int) + 1)],
      );
    provider = ActivityPageProvider();
  });

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  test('a failed load is an error, not an empty list', () async {
    odoo.on(model, 'search_count', (_) => throw const OdooRefusal('No access'));
    await provider.fetchContractActivityDetails();
    expect(provider.contractError, 'No access.');
    expect(provider.modelActivityContractLog, isNull);
    expect(provider.showContractShimmer, isFalse);

    odoo.on(model, 'search_count', (_) => 1);
    await provider.fetchContractActivityDetails();
    expect(provider.contractError, isNull);
    expect(shown(), [1]);
  });

  test('the fuel tab reports that the fuel types could not be read', () async {
    odoo.on(
      'ir.model.data',
      'check_object_reference',
      (_) => throw const ConnectionDrop(),
    );
    odoo.on(
      'fleet.vehicle',
      'fields_get',
      (_) => {
        'name': {'type': 'char'},
      },
    );
    await provider.fetchFuelLogActivity();
    expect(provider.fuelError, isNotNull);
    expect(provider.modelActivityFuelLog, isNull);
  });

  test('a page that fails to load keeps the rows and their number', () async {
    await provider.fetchContractActivityDetails();
    odoo.on(model, 'search_read', (_) => throw const ConnectionDrop());
    await provider.nextContractPage();
    expect(provider.contractError, isNotNull);
    expect(shown(), [1]);
    expect(provider.contractStartIndex, 1);
    expect(provider.contractTotalCount, 90);
  });

  test("another vehicle never shows the rows of the one before", () async {
    provider.setVehicleId(5);
    await provider.fetchContractActivityDetails();
    expect(shown(), [1]);

    provider.setVehicleId(6);
    expect(shown(), isEmpty);
    odoo.on(model, 'search_count', (_) => throw const ConnectionDrop());
    await provider.fetchContractActivityDetails();
    expect(shown(), isEmpty);
    expect(provider.contractError, isNotNull);
  });

  test("a slow answer for the vehicle before is dropped", () async {
    /// Connects first, which may take a while.
    await provider.fetchContractActivityDetails();
    odoo.calls.clear();

    final slow = Completer<int>();
    odoo.on(model, 'search_count', (call) {
      return '${call.args}'.contains('vehicle_id, =, 5') ? slow.future : 0;
    });
    provider.setVehicleId(5);
    final first = provider.fetchContractActivityDetails();
    await waitUntil(() => odoo.callsTo(model, 'search_count').isNotEmpty);

    provider.setVehicleId(6);
    await provider.fetchContractActivityDetails();
    slow.complete(90);
    await first;
    expect(provider.contractTotalCount, 0);
  });

  test('another tab starts without the search and on the first page', () async {
    /// Connects first, which may take a while.
    await provider.fetchContractActivityDetails();
    provider.setSelectedActivityLog(3);
    provider.updateSearch('astra');
    await waitUntil(
      () =>
          '${odoo.callsTo(model, 'search_read').last.domain}'.contains('astra'),
    );
    await waitUntil(() => !provider.showContractShimmer);
    await provider.nextContractPage();
    expect(provider.canContractPrevious, isTrue);

    provider.setSelectedActivityLog(1);
    odoo.calls.clear();
    provider.setSelectedActivityLog(3);
    expect(provider.searchActivityText.text, isEmpty);
    await waitUntil(() => odoo.callsTo(model, 'search_read').isNotEmpty);
    final call = odoo.callsTo(model, 'search_read').single;
    expect(call.domain, isEmpty);
    expect(call.kwargs['offset'], 0);
  });

  test(
    'contracts keep the order of Odoo and say how often they cost',
    () async {
      await provider.fetchContractActivityDetails();
      final call = odoo.callsTo(model, 'search_read').single;
      expect(call.kwargs['order'], 'state desc, expiration_date, id');
      final row = provider.modelActivityContractLog!.records.single;
      expect(row.costFrequency, 'yearly');
      expect(row.currency, 'EUR');
    },
  );

  test('the insurance filter finds every type with insurance in its name', () {
    expect(provider.contractFilterDomains1['Insurance Expired']!.first, [
      'cost_subtype_id.name',
      'ilike',
      'insurance',
    ]);
  });
}
