import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/add_contracts/add_contracts_log_provider.dart';

import '../../helpers/fake_odoo.dart';

void main() {
  const model = 'fleet.vehicle.log.contract';
  late FakeOdoo odoo;
  late AddContractsLogProvider provider;

  Map<String, dynamic> contract(int id, {Object notes = false}) => {
    'id': id,
    'ins_ref': 'REF-$id',
    'start_date': '2026-01-01',
    'cost_subtype_id': [4, 'Leasing'],
    'insurer_id': [9, 'Vendor'],
    'purchaser_id': [7, 'Driver'],
    'expiration_date': '2026-12-31',
    'date': false,
    'amount': 100.0,
    'cost_generated': 25.0,
    'cost_frequency': 'monthly',
    'notes': notes,
    'vehicle_id': [5, 'Opel/Astra/1-AAA-1'],
    'state': 'open',
  };

  Map<String, dynamic> written() =>
      Map<String, dynamic>.from(odoo.callsTo(model, 'write').single.args[1]);

  setUp(() async {
    odoo = await FakeOdoo.start();
    odoo
      ..on(model, 'read', (call) => [contract((call.args[0] as List).first)])
      ..on(model, 'write', (_) => true)
      ..on(model, 'create', (_) => 31);
    provider = AddContractsLogProvider();
  });

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  group('editing', () {
    test('sends the changed field only: no dates, no services', () async {
      await provider.fetchContractLogDetails(8);
      provider.referenceTxtController.text = 'REF-NEW';
      expect(await provider.updateContractLog(), isTrue);
      expect(written(), {'ins_ref': 'REF-NEW'});
    });

    test('saving without a change sends nothing', () async {
      await provider.fetchContractLogDetails(8);
      expect(await provider.updateContractLog(), isTrue);
      expect(odoo.callsTo(model, 'write'), isEmpty);
    });

    test('a decimal comma is saved as typed', () async {
      await provider.fetchContractLogDetails(8);
      provider.recurringCostTxtController.text = '250,50';
      expect(await provider.updateContractLog(), isTrue);
      expect(written(), {'cost_generated': 250.5});
    });

    test('an unreadable amount is refused and nothing is sent', () async {
      await provider.fetchContractLogDetails(8);
      provider.activationCostTxtController.text = '12x';
      expect(await provider.updateContractLog(), isFalse);
      expect(provider.saveErrorMessage, contains('Activation Cost'));
      expect(odoo.callsTo(model, 'write'), isEmpty);
    });

    test('a cleared expiration date is saved as empty', () async {
      await provider.fetchContractLogDetails(8);
      provider.setDate(provider.contractExpirationTxtController, null);
      expect(await provider.updateContractLog(), isTrue);
      expect(written(), {'expiration_date': false});
    });

    test('formatted terms are left alone', () async {
      odoo.on(
        model,
        'read',
        (_) => [contract(8, notes: '<p>Only <b>tyres</b></p>')],
      );
      await provider.fetchContractLogDetails(8);
      expect(provider.termsHaveFormatting, isTrue);
      provider.referenceTxtController.text = 'REF-NEW';
      await provider.updateContractLog();
      expect(written(), {'ins_ref': 'REF-NEW'});
    });

    test("a refusal shows Odoo's reason and keeps the form", () async {
      await provider.fetchContractLogDetails(8);
      odoo.on(
        model,
        'write',
        (_) => throw const OdooRefusal('This contract is locked'),
      );
      provider.referenceTxtController.text = 'REF-NEW';
      expect(await provider.updateContractLog(), isFalse);
      expect(provider.saveErrorMessage, 'This contract is locked.');
      expect(provider.referenceTxtController.text, 'REF-NEW');
      expect(provider.isSaveLoading, isFalse);
    });

    test('a slow answer for the contract opened before is dropped', () async {
      /// Connects first, which may take a while.
      await provider.fetchContractLogDetails(9);
      odoo.calls.clear();

      final slow = Completer<List<Map<String, dynamic>>>();
      odoo.on(model, 'read', (call) {
        final id = (call.args[0] as List).first as int;
        return id == 8 ? slow.future : [contract(id)];
      });
      final first = provider.fetchContractLogDetails(8);
      await waitUntil(() => odoo.callsTo(model, 'read').isNotEmpty);

      provider.resetData();
      await provider.fetchContractLogDetails(9);
      slow.complete([contract(8)]);
      await first;

      expect(provider.logId, 9);
      expect(provider.referenceTxtController.text, 'REF-9');
    });
  });

  group('creating', () {
    test('sends the filled fields, and the vehicle as context', () async {
      provider
        ..selectedVehicleId = 5
        ..setDefaultDates();
      provider.activationCostTxtController.text = '1.250,50';
      expect(await provider.createContractLog(), isTrue);

      final call = odoo.callsTo(model, 'create').single;
      final values = Map<String, dynamic>.from(call.args.first);
      expect(values['vehicle_id'], 5);
      expect(values['amount'], 1250.5);
      expect(values['start_date'], isA<String>());
      expect(values['expiration_date'], isA<String>());
      expect(values, isNot(contains('service_ids')));
      expect(values, isNot(contains('purchaser_id')));
      expect(call.kwargs['context']['active_id'], 5);
      expect(provider.createdLogId, 31);
    });

    test('without an expiration date Odoo is told so', () async {
      provider
        ..selectedVehicleId = 5
        ..setDefaultDates()
        ..setDate(provider.contractExpirationTxtController, null);
      expect(await provider.createContractLog(), isTrue);
      final values = odoo.callsTo(model, 'create').single.args.first as Map;
      expect(values['expiration_date'], false);
    });

    test('a vendor that was typed but not chosen is refused', () async {
      provider
        ..selectedVehicleId = 5
        ..setDefaultDates();
      provider.vendorTxtController.text = 'Some garage';
      expect(await provider.createContractLog(), isFalse);
      expect(provider.saveErrorMessage, startsWith('Vendor'));
      expect(odoo.callsTo(model, 'create'), isEmpty);
    });

    test('a dropped connection is not reported as saved', () async {
      odoo.on(model, 'create', (_) => throw const ConnectionDrop());
      provider
        ..selectedVehicleId = 5
        ..setDefaultDates();
      expect(await provider.createContractLog(), isFalse);
      expect(provider.saveErrorMessage, isNotEmpty);
      expect(provider.createdLogId, isNull);
      expect(provider.selectedVehicleId, 5);
    });
  });
}
