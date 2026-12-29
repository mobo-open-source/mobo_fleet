import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/models/appsession.dart';
import 'package:mobo_projects/core/services/session_service.dart';
import 'package:mobo_projects/core/services/session_store.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Session ids and passwords live in secure storage, per server. What an older
/// version kept elsewhere is moved without signing anyone out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const server = 'https://odoo.test';

  AppSessionData session(String id, {String url = server}) => AppSessionData(
    odooSession: OdooSession(
      id: id,
      userId: 2,
      partnerId: 3,
      companyId: 1,
      allowedCompanies: const [],
      userLogin: 'admin',
      userName: 'Admin',
      userLang: 'en_US',
      userTz: 'UTC',
      isSystem: false,
      dbName: 'db',
      serverVersion: '19.0',
    ),
    password: 'secret of $url',
    serverUrl: url,
    database: 'db',
  );

  Map<String, dynamic> oldAccount(String id, String url, {int userId = 2}) => {
    'id': '$userId',
    'userId': '$userId',
    'serverUrl': url,
    'database': 'db',
    'username': 'user$userId',
    'sessionId': id,
  };

  Future<String> allPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getKeys().map((k) => '$k=${prefs.get(k)}').join('\n');
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('a user signed in on an older version stays signed in', () async {
    SharedPreferences.setMockInitialValues({
      'isLoggedIn': true,
      'sessionId': 'old-sid',
      'userLogin': 'admin',
      'userId': 2,
      'database': 'db',
      'serverUrl': server,
      'serverVersion': '18.0',
    });
    FlutterSecureStorage.setMockInitialValues({
      'session_password_username_admin': 'secret',
    });

    for (var start = 0; start < 2; start++) {
      final restored = await AppSessionData.fromPrefs();
      expect(restored!.sessionId, 'old-sid');
      expect(restored.password, 'secret');
      expect(await allPreferences(), isNot(contains('old-sid')));
    }
  });

  test('a missing password does not sign the user out', () async {
    await session('sid').saveToPrefs();
    FlutterSecureStorage.setMockInitialValues({});
    await SessionStore.saveCurrent('sid');

    final restored = await AppSessionData.fromPrefs();
    expect(restored!.sessionId, 'sid');
    expect(restored.password, isEmpty);
  });

  test('neither the id nor the password reaches the preferences', () async {
    await session('new-sid').saveToPrefs();

    final saved = await allPreferences();
    expect(saved, isNot(contains('new-sid')));
    expect(saved, isNot(contains('secret')));
    expect((await AppSessionData.fromPrefs())!.sessionId, 'new-sid');
  });

  test('the same login on two servers keeps two passwords', () async {
    await session('a', url: 'https://one.test').saveToPrefs();
    await session('b', url: 'https://two.test').saveToPrefs();

    final passwords = await const FlutterSecureStorage().readAll();
    expect(
      passwords.values,
      containsAll(['secret of https://one.test', 'secret of https://two.test']),
    );
    expect(
      (await AppSessionData.fromPrefs())!.password,
      'secret of https://two.test',
    );
  });

  test('saved accounts keep their sessions, and a removed one is forgotten; '
      'a password two servers share is not used', () async {
    SharedPreferences.setMockInitialValues({
      'stored_accounts': [
        jsonEncode(oldAccount('sid-a', 'https://one.test')),
        jsonEncode(oldAccount('sid-b', 'https://two.test')),
        jsonEncode(oldAccount('sid-c', 'https://one.test', userId: 5)),
      ],
    });
    FlutterSecureStorage.setMockInitialValues({
      'password_2_db': 'of one of them',
      'password_5_db': 'clear owner',
    });

    final service = SessionService.instance;
    await service.initialize();

    final accounts = service.storedAccounts;
    expect(accounts.map((a) => a['sessionId']), ['sid-a', 'sid-b', 'sid-c']);
    expect(await allPreferences(), isNot(contains('sid-')));

    expect(await service.retrievePassword(accounts[0]), isNull);
    expect(await service.retrievePassword(accounts[1]), isNull);
    expect(await service.retrievePassword(accounts[2]), 'clear owner');

    await service.removeStoredAccount(2);
    final left = await const FlutterSecureStorage().readAll();
    expect(left.values, containsAll(['sid-a', 'sid-b', 'of one of them']));
    expect(left.values, isNot(contains('sid-c')));
    expect(left.values, isNot(contains('clear owner')));
  });

  test('two replacements in a row end on the newest id', () async {
    await SessionStore.saveCurrent('one');

    await Future.wait([
      SessionStore.replaceCurrent('one', 'two'),
      SessionStore.replaceCurrent('two', 'three'),
      SessionStore.replaceCurrent('one', 'stale'),
    ]);

    expect(await SessionStore.current(), 'three');
  });
}
