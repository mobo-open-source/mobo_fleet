import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/features/profile/providers/profile_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_odoo.dart';

/// Profile edits: what is sent, what is kept for later, and for whom.
void main() {
  late FakeOdoo odoo;
  late ProfileProvider provider;

  /// The users by id, as `res.users` has them.
  late Map<int, Map<String, dynamic>> users;
  late Map<String, dynamic> contact;

  final photo = base64Encode([1, 2, 3]);

  Map<String, dynamic> user(int id, {Map<String, dynamic> hr = const {}}) => {
    'id': id,
    'name': 'User $id',
    'login': 'user$id',
    'email': 'user$id@example.com',
    'website': false,
    'function': false,
    'image_1920': false,
    'image_128': false,
    'company_id': [1, 'My Company'],
    'partner_id': [30 + id, 'User $id'],
    ...hr,
  };

  /// Starts an Odoo with HR when [hr] has the user's employee fields.
  Future<void> start({Map<String, dynamic> hr = const {}}) async {
    odoo = await FakeOdoo.start(version: '18.0');
    users = {2: user(2, hr: hr), 3: user(3, hr: hr)};
    contact = {
      'phone': '100',
      'mobile': '200',
      'street': 'Office Road 1',
      'street2': false,
      'city': 'Brussels',
      'zip': '1000',
      'state_id': false,
      'country_id': [20, 'Belgium'],
    };
    odoo
      ..on(
        'res.users',
        'fields_get',
        (_) => {
          for (final field in hr.keys) field: {'readonly': false},
        },
      )
      ..on('res.partner', 'fields_get', (_) => {'mobile': <String, dynamic>{}})
      ..on('res.users', 'read', (call) => [users[call.args[0][0]]])
      ..on(
        'res.partner',
        'read',
        (call) => [
          {'id': call.args[0][0], ...contact},
        ],
      )
      ..on('res.users', 'write', (call) {
        users[call.args[0][0]]!.addAll(
          Map<String, dynamic>.from(call.args[1] as Map),
        );
        return true;
      })
      ..on('res.partner', 'write', (call) {
        contact.addAll(Map<String, dynamic>.from(call.args[1] as Map));
        return true;
      });
    provider = ProfileProvider();
    await provider.fetchUserProfile();
    expect(provider.error, isNull);
  }

  tearDown(() async {
    provider.dispose();
    await odoo.stop();
  });

  Never drop(OdooCall _) => throw const ConnectionDrop();

  group('an edit made without a connection', () {
    test('is never sent as, or shown to, another account', () async {
      await start();
      final write = odoo.callsTo('res.users', 'write').length;
      odoo.on('res.users', 'write', drop);
      final result = await provider.save({'name': 'New Name'});
      expect(result.waiting, {'name': 'New Name'});
      expect(provider.hasPendingUpdates, isTrue);

      odoo.on('res.users', 'write', (_) => true);
      final before = odoo.callsTo('res.users', 'write').length;
      expect(before, greaterThan(write));

      /// Not even when the app forgot to clear the provider.
      await odoo.signIn(userId: 3);
      await provider.processPendingUpdates();
      await provider.fetchUserProfile();
      await provider.processPendingUpdates();

      expect(provider.userData!['name'], 'User 3');
      expect(provider.hasPendingUpdates, isFalse);
      expect(odoo.callsTo('res.users', 'write'), hasLength(before));
    });

    test(
      'of an older version, which did not say whose it is, is dropped',
      () async {
        await start();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'user_profile_pending_users',
          jsonEncode({'name': 'Someone Else'}),
        );
        provider.dispose();
        provider = ProfileProvider();
        await provider.fetchUserProfile();

        expect(provider.userData!['name'], 'User 2');
        expect(provider.hasPendingUpdates, isFalse);
        expect(prefs.getString('user_profile_pending_users'), isNull);
      },
    );

    test('is shown, survives a restart, and is sent once', () async {
      await start();
      odoo.on('res.users', 'write', drop);
      await provider.save({'name': 'New Name'});
      expect(provider.userData!['name'], 'New Name');

      final sent = <Object?>[];
      odoo.on('res.users', 'write', (call) {
        sent.add(call.args[1]);
        users[2]!['name'] = 'New Name';
        return true;
      });
      provider.dispose();
      provider = ProfileProvider();
      await provider.fetchUserProfile();
      expect(provider.userData!['name'], 'New Name');
      await provider.processPendingUpdates();
      await provider.processPendingUpdates();

      expect(sent, [
        {'name': 'New Name'},
      ]);
      expect(provider.hasPendingUpdates, isFalse);
    });

    test('that Odoo refuses later is dropped, not kept as saved', () async {
      await start();
      odoo.on('res.users', 'write', drop);
      await provider.save({'name': 'New Name'});

      odoo.on(
        'res.users',
        'write',
        (_) => throw const OdooRefusal('Not this name'),
      );
      expect(await provider.processPendingUpdates(), isFalse);
      expect(provider.hasPendingUpdates, isFalse);
      expect(provider.userData!['name'], 'User 2');
    });
  });

  test('a refused photo is reported, and the old one stays', () async {
    await start();
    odoo.on(
      'res.users',
      'write',
      (_) => throw const OdooRefusal('This file is not a picture'),
    );
    final result = await provider.save({'image_1920': photo});

    expect(result.saved, isEmpty);
    expect(result.waiting, isEmpty);
    expect(
      describeRefusals(result.refused),
      'Photo: This file is not a picture.',
    );
    expect(provider.userAvatar, isNull);
    expect(provider.hasPendingUpdates, isFalse);
  });

  test('one refused field does not hold back the others', () async {
    await start();
    odoo.on(
      'res.partner',
      'write',
      (_) => throw const OdooRefusal('Contacts are read-only'),
    );
    final result = await provider.save({'name': 'New Name', 'website': 'a.be'});

    expect(result.saved, {'name': 'New Name'});
    expect(result.refused.single.change, {'website': 'a.be'});
    expect(provider.userData!['name'], 'New Name');
    expect(provider.userData!['website'], isFalse);
  });

  test(
    'a private address is edited where it is, one field at a time',
    () async {
      await start(
        hr: {
          'job_title': false,
          'work_phone': false,
          'mobile_phone': false,
          'employee_id': [7, 'User 2'],
          'private_street': 'Home Lane 5',
          'private_street2': false,
          'private_city': 'Ghent',
          'private_zip': '9000',
          'private_state_id': false,
          'private_country_id': [20, 'Belgium'],
        },
      );
      expect(provider.userData!['street'], 'Home Lane 5');

      await provider.save({'street': 'Home Lane 6'});

      expect(odoo.callsTo('res.users', 'write').single.args[1], {
        'private_street': 'Home Lane 6',
      });
      expect(odoo.callsTo('res.partner', 'write'), isEmpty);
      expect(provider.userData!['city'], 'Ghent');
    },
  );

  test('a save is given up when the user switches account meanwhile', () async {
    await start();
    odoo.on('res.users', 'write', (_) async {
      await odoo.signIn(userId: 3);
      return true;
    });
    await expectLater(
      provider.save({'name': 'New Name', 'email': 'new@example.com'}),
      throwsA(isA<AccountChangedException>()),
    );
    expect(odoo.callsTo('res.users', 'write'), hasLength(1));
  });

  test('the next account never sees the previous profile', () async {
    await start();
    await odoo.signIn(userId: 3);
    odoo.on(
      'res.users',
      'read',
      (_) => throw const OdooRefusal('Something is wrong here'),
    );
    await provider.fetchUserProfile();

    expect(provider.userData, isNull);
    expect(provider.error, 'Something is wrong here.');
    expect(provider.isConnectivityFailure, isFalse);
  });

  test(
    'the states of a country chosen earlier never replace the newer',
    () async {
      await start();
      odoo.on('res.country.state', 'search_read', (call) async {
        final country = call.args[0][0][2] as int;
        if (country == 1) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        return [
          {'id': country * 10, 'name': 'State of $country', 'code': 'S'},
        ];
      });
      await Future.wait([provider.loadStates(1), provider.loadStates(2)]);

      expect(provider.states.single['id'], 20);
      expect(provider.isLoadingStates, isFalse);
    },
  );
}
