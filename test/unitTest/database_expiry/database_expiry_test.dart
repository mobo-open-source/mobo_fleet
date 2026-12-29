import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobo_projects/core/utils/database_expiry.dart';
import 'package:odoo_rpc/odoo_rpc.dart';

/// The expiry gate fails *open*: only a definite "expired" turns anyone away,
/// and every way of not knowing (no key, bad shape, a failed or slow call) is
/// "let them in". These tests pin the rule and that asymmetry down.
void main() {
  /// 2026-11-25 12:00:00 UTC -- a fixed "now" so the 12-hour rounding edge
  /// is exact.
  final now = DateTime.utc(2026, 11, 25, 12);

  group('hasExpired', () {
    test('a past date is expired, a future one is not', () {
      expect(DatabaseExpiry.hasExpired('2026-11-20', now: now), isTrue);
      expect(DatabaseExpiry.hasExpired('2026-12-30', now: now), isFalse);
    });

    test('a date-only value means midnight UTC of that day', () {
      expect(DatabaseExpiry.hasExpired('2026-11-25', now: now), isTrue);
      expect(DatabaseExpiry.hasExpired('2026-11-26', now: now), isFalse);
    });

    test('expiring exactly now is expired', () {
      expect(
        DatabaseExpiry.hasExpired('2026-11-25 12:00:00', now: now),
        isTrue,
      );
    });

    test('Math.round rule: 11h59m left is expired, exactly 12h is not', () {
      expect(
        DatabaseExpiry.hasExpired('2026-11-25 23:59:00', now: now),
        isTrue,
      );
      expect(
        DatabaseExpiry.hasExpired('2026-11-26 00:00:00', now: now),
        isFalse,
      );
    });

    test('12 hours past is expired', () {
      expect(
        DatabaseExpiry.hasExpired('2026-11-25 00:00:00', now: now),
        isTrue,
      );
    });

    test('accepts the ISO "T" form and ignores a fraction / zone tail', () {
      expect(
        DatabaseExpiry.hasExpired('2026-12-30T10:00:00', now: now),
        isFalse,
      );
      expect(
        DatabaseExpiry.hasExpired('2020-01-01T10:00:00.123456+00:00', now: now),
        isTrue,
      );
      expect(
        DatabaseExpiry.hasExpired('2030-01-01 00:00:00.5Z', now: now),
        isFalse,
      );
    });

    test('anything that is not a date string is not expired', () {
      for (final value in <Object?>[null, false, true, '', 'never', 42, 0]) {
        expect(
          DatabaseExpiry.hasExpired(value, now: now),
          isFalse,
          reason: '$value',
        );
      }
    });

    test('impossible dates that match the pattern are not expired', () {
      /// `DateTime.utc` would roll these over into real (past) dates.
      for (final value in [
        '2020-13-01',
        '2020-02-30',
        '2020-01-32',
        '2020-01-01 25:00:00',
        '2020-01-01 10:61:00',
      ]) {
        expect(
          DatabaseExpiry.hasExpired(value, now: now),
          isFalse,
          reason: value,
        );
      }
    });

    test('a non-UTC "now" gives the same answer', () {
      final local = now.toLocal();
      expect(
        DatabaseExpiry.hasExpired('2026-11-25 23:59:00', now: local),
        isTrue,
      );
      expect(
        DatabaseExpiry.hasExpired('2026-11-26 00:00:00', now: local),
        isFalse,
      );
    });
  });

  group('check', () {
    Future<dynamic> unexpectedParam() async =>
        fail('the config parameter must not be read');

    test('expired / valid, from the session info', () async {
      expect(
        await DatabaseExpiry.check(
          readSessionInfo: () async => {'expiration_date': '2020-01-01'},
          readParameter: unexpectedParam,
        ),
        isTrue,
      );
      expect(
        await DatabaseExpiry.check(
          readSessionInfo: () async => {'expiration_date': '2999-01-01'},
          readParameter: unexpectedParam,
        ),
        isFalse,
      );
    });

    test(
      'a map without the key (Community) is not expired, parameter unread',
      () async {
        expect(
          await DatabaseExpiry.check(
            readSessionInfo: () async => {'uid': 2},
            readParameter: unexpectedParam,
          ),
          isFalse,
        );
      },
    );

    test('a false value is not expired, parameter unread', () async {
      expect(
        await DatabaseExpiry.check(
          readSessionInfo: () async => {'expiration_date': false},
          readParameter: unexpectedParam,
        ),
        isFalse,
      );
    });

    test('a non-map answer is not expired, parameter unread', () async {
      for (final answer in <Object?>[null, 'oops', 7, <int>[]]) {
        expect(
          await DatabaseExpiry.check(
            readSessionInfo: () async => answer,
            readParameter: unexpectedParam,
          ),
          isFalse,
        );
      }
    });

    test('falls back to the parameter only when session info throws', () async {
      var parameterReads = 0;
      expect(
        await DatabaseExpiry.check(
          readSessionInfo: () async => throw Exception('boom'),
          readParameter: () async {
            parameterReads++;
            return '2020-01-01';
          },
        ),
        isTrue,
      );
      expect(parameterReads, 1);
    });

    test('everything failing is not expired', () async {
      expect(
        await DatabaseExpiry.check(
          readSessionInfo: () async => throw Exception('a'),
          readParameter: () async => throw Exception('b'),
        ),
        isFalse,
      );
    });
  });

  group('isExpired', () {
    http.Response json(Object result) => http.Response(
      jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': result}),
      200,
      headers: {'content-type': 'application/json'},
    );

    test('reads the session info', () async {
      final paths = <String>[];
      final client = OdooClient(
        'https://odoo.test',
        httpClient: MockClient((request) async {
          paths.add(request.url.path);
          return json({'uid': 2, 'expiration_date': '2020-01-01'});
        }),
      );

      expect(await DatabaseExpiry.isExpired(client), isTrue);
      expect(paths, ['/web/session/get_session_info']);
    });

    test('falls back to ir.config_parameter when session info fails', () async {
      final paths = <String>[];
      final client = OdooClient(
        'https://odoo.test',
        httpClient: MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path == '/web/session/get_session_info') {
            return http.Response('not json', 500);
          }
          return json('2020-01-01');
        }),
      );

      expect(await DatabaseExpiry.isExpired(client), isTrue);
      expect(paths, ['/web/session/get_session_info', '/web/dataset/call_kw']);
    });

    testWidgets('gives up (not expired) after the 10 s timeout', (
      tester,
    ) async {
      final client = OdooClient(
        'https://odoo.test',
        httpClient: MockClient((_) => Completer<http.Response>().future),
      );

      bool? result;
      DatabaseExpiry.isExpired(client).then((v) => result = v);

      await tester.pump(const Duration(seconds: 9));
      expect(result, isNull, reason: 'still waiting at 9 s');

      await tester.pump(const Duration(seconds: 2));
      expect(result, isFalse);
    });
  });

  group('error classification', () {
    test('the exception reads as exactly the expired message', () {
      expect(
        const DatabaseExpiredException().toString(),
        DatabaseExpiredException.message,
      );
      expect(
        DatabaseExpiredException.message,
        'This database has expired. Please contact your administrator or '
        'Odoo to renew the subscription.',
      );
    });

    test('Odoo\'s own expiry refusal is recognised', () {
      expect(
        DatabaseExpiry.looksLikeExpiryError('This database has expired.'),
        isTrue,
      );
      expect(
        DatabaseExpiry.looksLikeExpiryError('Please renew the subscription'),
        isTrue,
      );

      /// Our own message contains "database", the word a wrong-database
      /// classifier keys on -- it must still read as an expiry.
      expect(
        DatabaseExpiry.looksLikeExpiryError(DatabaseExpiredException.message),
        isTrue,
      );
    });

    test('ordinary errors still classify as before', () {
      expect(DatabaseExpiry.looksLikeExpiryError('invalid database'), isFalse);
      expect(DatabaseExpiry.looksLikeExpiryError('Access Denied'), isFalse);
      expect(
        DatabaseExpiry.looksLikeExpiryError('Wrong login/password'),
        isFalse,
      );
    });
  });
}
