import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobo_projects/core/utils/device_user_agent.dart';

void main() {
  test(
    'Android reads as the app, then the phone; Odoo sees Android Mozilla',
    () {
      final ua = DeviceUserAgent.build(
        platform: DevicePlatform.android,
        osVersion: '15',
        model: 'Motorola moto g45 5G',
        appVersion: '1.0.1',
      );
      expect(
        ua,
        'MoboFleet/1.0.1 (Linux; Android 15; Motorola moto g45 5G) Mozilla/5.0',
      );
      expect(DeviceUserAgent.odooReads(ua), ('android', 'mozilla'));
    },
  );

  test('iPhone reads as iphone + mozilla', () {
    final ua = DeviceUserAgent.build(
      platform: DevicePlatform.iphone,
      osVersion: '17.5',
      model: 'iPhone 15 Pro',
      appVersion: '1.0.1',
    );
    expect(DeviceUserAgent.odooReads(ua), ('iphone', 'mozilla'));
  });

  test('a model that Odoo would misread as a browser is dropped', () {
    final ua = DeviceUserAgent.build(
      platform: DevicePlatform.android,
      osVersion: '14',
      model: 'Motorola Edge 40',
      appVersion: '1.0.1',
    );
    expect(ua, isNot(contains('Edge')));
    expect(DeviceUserAgent.odooReads(ua), ('android', 'mozilla'));
  });

  test('every dart:io based request carries the app user agent', () async {
    final server = await HttpServer.bind('127.0.0.1', 0);
    String? seen;
    server.listen((req) {
      seen = req.headers.value('user-agent');
      req.response.write('ok');
      req.response.close();
    });
    final previous = HttpOverrides.current;
    HttpOverrides.global = DeviceUserAgentOverrides(previous);
    addTearDown(() async {
      HttpOverrides.global = previous;
      await server.close(force: true);
    });

    await http.get(Uri.parse('http://127.0.0.1:${server.port}/'));
    expect(seen, startsWith('MoboFleet'));

    // An explicit header still wins (reset-password / 2FA flows).
    await http.get(
      Uri.parse('http://127.0.0.1:${server.port}/'),
      headers: {'User-Agent': 'Custom/1'},
    );
    expect(seen, 'Custom/1');
  });
}
