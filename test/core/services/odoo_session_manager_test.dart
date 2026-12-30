import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/models/appsession.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:mobo_projects/core/services/session_store.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeping one account's session alive, and apart from the next one's.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AppSessionData session(String id, {int userId = 2, String? url}) =>
      AppSessionData(
        odooSession: OdooSession(
          id: id,
          userId: userId,
          partnerId: 3,
          companyId: 1,
          allowedCompanies: const [],
          userLogin: 'user$userId',
          userName: 'User $userId',
          userLang: 'en_US',
          userTz: 'UTC',
          isSystem: false,
          dbName: 'db',
          serverVersion: '19.0',
        ),
        password: 'secret',
        serverUrl: url ?? 'https://odoo.test',
        database: 'db',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      );

  setUp(() {
    HttpOverrides.global = null;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  /// A server that answers with [cookie], as [contentType].
  Future<String> serve(String cookie, ContentType contentType) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response
        ..headers.contentType = contentType
        ..headers.set('set-cookie', cookie)
        ..write(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': true}));
      await request.response.close();
    });
    return 'http://127.0.0.1:${server.port}';
  }

  test('a session id Odoo replaces is stored and used from then on', () async {
    final url = await serve('session_id=new-id; Path=/', ContentType.json);
    await OdooSessionManager.updateSession(session('old-id', url: url));

    final result = await OdooSessionManager.callWithSession(
      (client) => client.callRPC('/web/session/check', 'call', {}),
    );
    await pumpEventQueue();

    expect(result, isTrue);
    expect(await SessionStore.current(), 'new-id');
    expect(OdooSessionManager.latestSessionId('old-id'), 'new-id');
  });

  test('a cookie of a page that is not Odoo\'s is ignored', () async {
    final url = await serve('session_id=wifi-login; Path=/', ContentType.html);
    await OdooSessionManager.updateSession(session('mine', url: url));

    await OdooSessionManager.callWithSession(
      (client) => client.callRPC('/web/session/check', 'call', {}),
    );
    await pumpEventQueue();

    expect(await SessionStore.current(), 'mine');
  });

  test('an answer for the previous account does not reach the next', () async {
    await OdooSessionManager.updateSession(session('first'));
    final answer = Completer<String>();
    final asked = Completer<void>();
    final call = OdooSessionManager.callWithSession((_) {
      asked.complete();
      return answer.future;
    });
    final outcome = expectLater(call, throwsA(isA<AccountChangedException>()));
    await asked.future;

    await OdooSessionManager.updateSession(session('second', userId: 5));
    answer.complete('records of the first account');

    await outcome;
    expect(await SessionStore.current(), 'second');
  });

  test('nor does its error', () async {
    await OdooSessionManager.updateSession(session('first'));
    final answer = Completer<String>();
    final asked = Completer<void>();
    final call = OdooSessionManager.callWithSession((_) {
      asked.complete();
      return answer.future;
    });
    final outcome = expectLater(call, throwsA(isA<AccountChangedException>()));
    await asked.future;

    await OdooSessionManager.updateSession(session('second', userId: 5));
    answer.completeError(OdooSessionExpiredException('Session expired'));

    await outcome;
    expect((await OdooSessionManager.getCurrentSession())!.userId, 5);
  });

  test('a switch that can\'t be saved leaves the account as it was', () async {
    await OdooSessionManager.updateSession(session('first'));
    FlutterSecureStorage.setMockInitialValues(Map.unmodifiable({}));

    await expectLater(
      OdooSessionManager.updateSession(session('second', userId: 5)),
      throwsUnsupportedError,
    );

    expect((await OdooSessionManager.getCurrentSession())!.userId, 2);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('userId'), 2);
  });
}
