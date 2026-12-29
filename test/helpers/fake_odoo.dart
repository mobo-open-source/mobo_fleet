import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/models/appsession.dart';
import 'package:mobo_projects/core/services/fleet_capabilities.dart';
import 'package:mobo_projects/core/services/fleet_fuel_types.dart';
import 'package:mobo_projects/core/services/odoo_field_support.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One `call_kw` request the app made.
class OdooCall {
  OdooCall(Map<String, dynamic> params)
    : model = params['model'] as String,
      method = params['method'] as String,
      args = params['args'] as List<dynamic>,
      kwargs = params['kwargs'] as Map<String, dynamic>;

  final String model;
  final String method;
  final List<dynamic> args;
  final Map<String, dynamic> kwargs;

  List<dynamic> get domain => (kwargs['domain'] ?? const []) as List<dynamic>;

  @override
  String toString() => '$model.$method';
}

/// Thrown by a handler of [FakeOdoo] to answer with an Odoo error.
class OdooRefusal implements Exception {
  const OdooRefusal(this.message);
  final String message;
}

/// Thrown by a handler of [FakeOdoo] to drop the connection without an answer.
class ConnectionDrop implements Exception {
  const ConnectionDrop();
}

typedef OdooHandler = FutureOr<dynamic> Function(OdooCall call);

/// A small Odoo on this machine, with the app signed in to it, so a test goes
/// through the app's real session and RPC code.
class FakeOdoo {
  FakeOdoo._(this._server);

  final HttpServer _server;
  final Map<String, OdooHandler> _handlers = {};

  /// Every request so far, in order.
  final List<OdooCall> calls = [];

  /// Starts the server and signs in. [version] is the Odoo version it reports.
  static Future<FakeOdoo> start({String version = '19.0'}) async {
    TestWidgetsFlutterBinding.ensureInitialized();

    /// The test binding answers every HTTP request with 400 otherwise.
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});

    final odoo = FakeOdoo._(await HttpServer.bind('127.0.0.1', 0));
    odoo._server.listen(odoo._answer);
    OdooFieldSupport.reset();
    FleetCapabilities.reset();
    FleetFuelTypes.reset();
    await odoo.signIn(version: version);
    return odoo;
  }

  /// Signs the app in as [userId], which switches accounts when it was another.
  Future<void> signIn({int userId = 2, String version = '19.0'}) =>
      OdooSessionManager.updateSession(
        AppSessionData(
          odooSession: OdooSession(
            id: 'session$userId',
            userId: userId,
            partnerId: 3,
            companyId: 1,
            allowedCompanies: const [],
            userLogin: 'fleet@example.com',
            userName: 'Fleet',
            userLang: 'en_US',
            userTz: 'UTC',
            isSystem: false,
            dbName: 'fleet',
            serverVersion: version,
          ),
          password: '',
          serverUrl: 'http://127.0.0.1:${_server.port}',
          database: 'fleet',
        ),
      );

  Future<void> stop() => _server.close(force: true);

  /// Answers [method] of [model] with what [handler] returns.
  void on(String model, String method, OdooHandler handler) =>
      _handlers['$model.$method'] = handler;

  /// The requests for [method] of [model] so far.
  List<OdooCall> callsTo(String model, String method) => [
    for (final call in calls)
      if (call.model == model && call.method == method) call,
  ];

  Future<void> _answer(HttpRequest request) async {
    final body = jsonDecode(await utf8.decodeStream(request)) as Map;
    if (request.uri.path != '/web/dataset/call_kw') {
      return _send(request, {'result': false});
    }
    final call = OdooCall(Map<String, dynamic>.from(body['params'] as Map));
    calls.add(call);
    try {
      final handler = _handlers['$call'];
      if (handler == null) throw OdooRefusal('No answer set for $call');
      await _send(request, {'result': await handler(call)});
    } on OdooRefusal catch (refusal) {
      await _send(request, {
        'error': {
          'code': 0,
          'message': 'Odoo Server Error',
          'data': {
            'name': 'odoo.exceptions.UserError',
            'message': refusal.message,
            'arguments': [refusal.message],
          },
        },
      });
    } on ConnectionDrop {
      (await request.response.detachSocket(writeHeaders: false)).destroy();
    }
  }

  Future<void> _send(HttpRequest request, Map<String, dynamic> answer) async {
    request.response.headers.contentType = ContentType.json;

    /// A kept connection leaves a timer behind, which a widget test refuses.
    request.response.persistentConnection = false;
    request.response.write(jsonEncode({'jsonrpc': '2.0', ...answer}));
    await request.response.close();
  }
}

/// Waits until [done], for work a test can't await itself.
Future<void> waitUntil(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue, reason: 'Still not done after 2 seconds');
}
