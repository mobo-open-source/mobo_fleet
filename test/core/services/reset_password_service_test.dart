import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobo_projects/core/services/reset_password_service.dart';

/// Odoo answers the reset form with status 200 whether the email went out or
/// not, and says which in an `alert-success` or `alert-danger` box. The texts
/// depend on the version and the language, the classes do not.
void main() {
  late List<http.Request> requests;

  Future<Map<String, dynamic>> reset(
    String outcome, {
    int formStatus = 200,
    String form = _form,
  }) {
    requests = [];
    Future<http.Response> handle(http.Request request) async {
      requests.add(request);
      final cookie = request.headers['Cookie'] ?? '';
      if (request.url.path == '/web/login') {
        return cookie.contains('session_id=bound')
            ? http.Response('<html></html>', 200)
            : http.Response(
                '',
                302,
                headers: {
                  'location': '/web/login',
                  'set-cookie': 'session_id=bound; Path=/; HttpOnly',
                },
              );
      }

      /// Without a database the route does not exist.
      if (!cookie.contains('session_id=bound')) return http.Response('', 404);
      if (request.method == 'GET') return http.Response(form, formStatus);
      return http.Response.bytes(
        outcome.codeUnits,
        request.bodyFields['csrf_token'] == 'tok' ? 200 : 400,
      );
    }

    return http.runWithClient(
      () => ResetPasswordService.sendResetPasswordEmail(
        serverUrl: 'odoo.test/',
        database: 'my db',
        login: 'user@example.com',
      ),
      () => MockClient(handle),
    );
  }

  test('an email Odoo confirms is reported as sent', () async {
    for (final text in [
      'Password reset instructions sent to your email address.',
      'Les instructions ont &#233;t&#233; envoy&#233;es',
    ]) {
      final result = await reset(_alert('success', text));
      expect(result['success'], isTrue);
    }
    expect(requests.first.url.toString(), startsWith('https://odoo.test/'));
    expect(requests.first.url.queryParameters['db'], 'my db');
    expect(requests.last.bodyFields['login'], 'user@example.com');
  });

  test('an answer that does not confirm it is not reported as sent', () async {
    for (final page in [
      '<html><body>Welcome</body></html>',
      '<html><body>Password reset: check your email</body></html>',
      _form,
    ]) {
      final result = await reset(page);
      expect(result['success'], isFalse);
      expect(result['message'], contains('did not confirm'));
    }
  });

  test('a refusal shows the reason Odoo gives', () async {
    final result = await reset(
      _alert('danger', 'No account found for &quot;user&quot;'),
    );
    expect(result['success'], isFalse);
    expect(result['message'], 'No account found for "user"');
  });

  test('a server with reset switched off sends to the administrator', () async {
    final result = await reset('', formStatus: 404);
    expect(result['success'], isFalse);
    expect(result['message'], contains('not enabled'));
    expect(requests.where((r) => r.method == 'POST'), isEmpty);
  });

  test('a form with a CAPTCHA says so when nothing was confirmed', () async {
    final result = await reset(
      _form,
      form: '$_form<script src="recaptcha/api.js"></script>',
    );
    expect(result['success'], isFalse);
    expect(result['message'], contains('CAPTCHA'));
  });
}

const _form =
    '<html><form class="oe_reset_password_form" method="post">'
    '<input type="hidden" name="csrf_token" value="tok"/>'
    '<input type="text" name="login"/></form></html>';

String _alert(String kind, String text) =>
    '<html><p class="alert alert-$kind" role="status">$text</p></html>';
