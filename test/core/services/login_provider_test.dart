import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/login/providers/login_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Loading the databases of the server typed in, against real local servers.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final servers = <HttpServer>[];

  Future<HttpServer> serve(FutureOr<Object?> Function() databases) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    servers.add(server);
    server.listen((request) async {
      final result = request.uri.path == '/web/database/list'
          ? await databases()
          : null;
      request.response
        ..statusCode = result == null ? 404 : 200
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': result}));
      await request.response.close();
    });
    return server;
  }

  String address(HttpServer server) => '127.0.0.1:${server.port}';

  setUp(() {
    HttpOverrides.global = null;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    for (final server in servers) {
      await server.close(force: true);
    }
    servers.clear();
  });

  test('the database last used on the server is selected', () async {
    final server = await serve(() => ['b', 'a', 'c']);
    SharedPreferences.setMockInitialValues({
      'server_db_map': jsonEncode({'http://${address(server)}': 'c'}),
    });
    final provider = LoginProvider()..setProtocol('http://');
    addTearDown(provider.dispose);
    while (!provider.isInitialized) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }

    provider.urlController.text = address(server);
    await provider.fetchDatabaseList();

    expect(provider.dropdownItems, ['a', 'b', 'c']);
    expect(provider.database, 'c');
    expect(provider.isLoadingDatabases, isFalse);
  });

  test('a late answer of the previous address is dropped', () async {
    final slowAnswer = Completer<List<String>>();
    final slow = await serve(() => slowAnswer.future);
    final fast = await serve(() => ['right']);
    final provider = LoginProvider()..setProtocol('http://');
    addTearDown(provider.dispose);

    provider.urlController.text = address(slow);
    final first = provider.fetchDatabaseList();
    provider.urlController.text = address(fast);
    await provider.fetchDatabaseList();
    slowAnswer.complete(['wrong']);
    await first;

    expect(provider.dropdownItems, ['right']);
    expect(provider.database, 'right');
  });

  test('a server that speaks only http is told apart from a certificate '
      'problem', () async {
    final server = await serve(() => ['db']);
    final provider = LoginProvider()..setProtocol('https://');
    addTearDown(provider.dispose);

    provider.urlController.text = address(server);
    await provider.fetchDatabaseList();

    expect(provider.errorMessage, contains('does not support HTTPS'));
    expect(provider.dropdownItems, isEmpty);
    expect(provider.isLoadingDatabases, isFalse);
  });
}
