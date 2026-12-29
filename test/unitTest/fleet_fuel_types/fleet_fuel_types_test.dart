import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/services/fleet_fuel_types.dart';

import '../../helpers/fake_odoo.dart';

void main() {
  late FakeOdoo odoo;

  setUp(() async => odoo = await FakeOdoo.start());
  tearDown(() => odoo.stop());

  void refuelling(OdooHandler handler) =>
      odoo.on('ir.model.data', 'check_object_reference', handler);
  int lookups() =>
      odoo.callsTo('ir.model.data', 'check_object_reference').length;

  test('a database without the refuelling type has no fuel types', () async {
    refuelling((_) => throw const OdooRefusal('No record found'));

    expect(await FleetFuelTypes.ids(), isEmpty);
    expect(await FleetFuelTypes.ids(), isEmpty);
    expect(lookups(), 1, reason: 'the answer is remembered');
  });

  test('a lost connection is not remembered as no fuel types', () async {
    refuelling((_) => throw const ConnectionDrop());
    await expectLater(FleetFuelTypes.ids(), throwsException);

    refuelling((_) => ['fleet.service.type', 5]);
    expect(await FleetFuelTypes.ids(), [5]);
  });

  test('a lookup from before a reset does not count for the next '
      'account', () async {
    final answers = [Completer<List<dynamic>>(), Completer<List<dynamic>>()];
    var asked = 0;
    refuelling((_) => answers[asked++].future);

    final before = FleetFuelTypes.ids();
    await waitUntil(() => lookups() == 1);
    FleetFuelTypes.reset();
    final after = FleetFuelTypes.ids();
    await waitUntil(() => lookups() == 2);

    answers[0].complete(['fleet.service.type', 5]);
    await before;
    final joined = FleetFuelTypes.ids();
    answers[1].complete(['fleet.service.type', 7]);

    expect(await after, [7]);
    expect(await joined, [7]);
    expect(await FleetFuelTypes.ids(), [7]);
    expect(lookups(), 2, reason: 'the old lookup left the running one alone');
  });

  test('types chosen while a lookup runs are used afterwards', () async {
    final first = Completer<List<dynamic>>();
    refuelling(
      (_) => lookups() == 1 ? first.future : ['fleet.service.type', 5],
    );

    final before = FleetFuelTypes.ids();
    await waitUntil(() => lookups() == 1);
    await FleetFuelTypes.setCustomIds([9]);
    first.complete(['fleet.service.type', 5]);
    await before;

    expect(await FleetFuelTypes.ids(), [5, 9]);
  });
}
