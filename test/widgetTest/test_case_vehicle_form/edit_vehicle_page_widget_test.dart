import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/dashboard/dashboard_provider.dart';
import 'package:mobo_projects/features/drivers/drivers_page_provider.dart';
import 'package:mobo_projects/features/vehicles/vehicles_provider.dart';
import 'package:mobo_projects/features/vehicles_details/edit_vehicles_details_page.dart';
import 'package:mobo_projects/features/vehicles_details/vehicles_details_provider.dart';
import 'package:provider/provider.dart';

import '../../helpers/fake_odoo.dart';

/// A dashboard that can't be refreshed.
class _FailingDashboard extends DashboardProvider {
  @override
  Future<void> refreshDashboard(BuildContext context) async =>
      throw Exception('offline');
}

const _record = <String, dynamic>{
  'id': 1,
  'display_name': 'Astra',
  'model_id': [3, 'Astra'],
  'license_plate': 'PLATE-1',
  'vehicle_type': 'car',
  'color': 'Blue',
  'odometer': 1500.0,
  'seats': 5,
  'doors': 4,
  'tag_ids': <int>[],
};

void main() {
  late FakeOdoo odoo;
  late VehiclesDetailsProvider provider;
  late DashboardProvider dashboard;

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      odoo = await FakeOdoo.start();
      odoo
        ..on(
          'fleet.vehicle',
          'fields_get',
          (_) => {
            for (final name in _record.keys)
              name: {'type': 'char', 'selection': <dynamic>[]},
          },
        )
        ..on('fleet.vehicle', 'search_count', (_) => 0)
        ..on('fleet.vehicle', 'search_read', (_) => [_record])
        ..on('fleet.vehicle', 'write', (_) => true);
    });
    provider = VehiclesDetailsProvider();
    dashboard = _FailingDashboard();
  }

  /// Lets the requests on their way finish, and shows the result. Their
  /// answers arrive in real time, and the page takes them in on a pump.
  Future<void> settle(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> open(WidgetTester tester, int vehicleId) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: provider),
          ChangeNotifierProvider(create: (_) => VehiclesProvider()),
          ChangeNotifierProvider(create: (_) => DriversPageProvider()),
          ChangeNotifierProvider.value(value: dashboard),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => EditVehiclesDetailsPage(vehicleId: vehicleId),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Finder saveButton() => find.byKey(const Key('add_edit_vehicle_key'));

  /// One test for the whole way through: a second one in this file would wait
  /// forever for work the first one's fake clock still holds.
  testWidgets('a failed load shows why and Retry instead of the form, then '
      'edits survive a tab switch and are saved, even if the dashboard cannot '
      'refresh', (tester) async {
    await start(tester);
    odoo.on(
      'fleet.vehicle',
      'search_read',
      (_) => throw const OdooRefusal('Try later'),
    );
    await open(tester, 1);
    await settle(tester, () => provider.detailsError != null);
    expect(find.textContaining('Try later'), findsOneWidget);
    expect(saveButton(), findsNothing);

    odoo.on('fleet.vehicle', 'search_read', (_) => [_record]);
    await tester.tap(find.text('Retry'));
    await settle(tester, () => provider.isVehicleLoaded(1));
    expect(find.text('PLATE-1'), findsOneWidget);
    expect(find.text('Make Vehicle Available'), findsNothing);

    await tester.tap(find.text('Model').last);
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextFormField, 'Blue'), 'Red');
    await tester.tap(find.text('Note'));
    await tester.pump();
    await tester.tap(find.text('Tax Info'));
    await tester.pump();

    await tester.tap(saveButton());
    await settle(
      tester,
      () => find.text('Vehicle updated successfully').evaluate().isNotEmpty,
    );
    expect(odoo.callsTo('fleet.vehicle', 'write').single.args, [
      [1],
      {'color': 'Red'},
    ]);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(EditVehiclesDetailsPage), findsNothing);

    /// The message closes itself.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.runAsync(odoo.stop);
  });
}
