import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Asks Odoo to email a password reset link, through its own web form.
class ResetPasswordService {
  const ResetPasswordService._();

  /// What a 404 from Odoo's reset route means.
  ///
  /// `/web/reset_password` belongs to the optional `auth_signup` module, whose
  /// controller answers 404 when reset is switched off (Settings, "Enable
  /// password reset from Login page"). Trying again later does not help, so
  /// the message sends the user to their administrator.
  static const String _unavailable =
      'Password reset is not enabled on this server. '
      'Please contact your administrator to reset your password.';

  static const String _sent =
      'Password reset email sent successfully. Please check your email for '
      'reset instructions.';

  /// The server answered, but not in a way that says the email was sent.
  static const String _unconfirmed =
      'The server did not confirm that a reset email was sent. Check your '
      'inbox, or contact your administrator.';

  static const String _captcha =
      'This server protects password reset with a CAPTCHA. Please reset your '
      'password in a browser, or contact your administrator.';

  static const Duration _timeout = Duration(seconds: 20);

  /// Requests a reset link for [login] and reports what Odoo said about it.
  ///
  /// Never throws. The returned map holds `success`, true only when Odoo
  /// confirmed that the email went out, and a `message` for the user.
  static Future<Map<String, dynamic>> sendResetPasswordEmail({
    required String serverUrl,
    required String database,
    required String login,
  }) async {
    final client = http.Client();
    try {
      return await _submitResetForm(
        client,
        _baseUrl(serverUrl),
        database.trim(),
        login.trim(),
      );
    } on TimeoutException {
      return _failure('The server took too long to answer. Please try again.');
    } on TlsException {
      return _failure(
        'The server\'s security certificate could not be verified. Please '
        'contact your administrator.',
      );
    } on SocketException {
      return _failure('Network error. Please check your internet connection.');
    } catch (_) {
      return _failure(
        'Could not send the reset email. Please try again later or contact '
        'your administrator.',
      );
    } finally {
      client.close();
    }
  }

  static Future<Map<String, dynamic>> _submitResetForm(
    http.Client client,
    String baseUrl,
    String database,
    String login,
  ) async {
    final cookies = <String, String>{};

    /// Odoo only finds the reset route once the session belongs to a database.
    /// On a server with several, naming it at `/web/login` is what ties the
    /// session to it; without that the route answers 404 even when reset is
    /// switched on.
    if (database.isNotEmpty) {
      await _get(
        client,
        '$baseUrl/web/login?db=${Uri.encodeQueryComponent(database)}',
        cookies,
      );
    }

    final resetUrl = '$baseUrl/web/reset_password';
    final form = await _get(client, resetUrl, cookies);
    if (form.statusCode != 200) {
      return _failure(
        form.statusCode == 404
            ? _unavailable
            : 'Unable to load the reset form (status ${form.statusCode}). '
                  'Please try again later.',
      );
    }

    final request = http.Request('POST', Uri.parse(resetUrl))
      ..followRedirects = false
      ..headers.addAll(_headers(cookies))
      ..headers['Origin'] = baseUrl
      ..headers['Referer'] = resetUrl
      ..bodyFields = {
        'csrf_token': _csrfToken(form.body) ?? '',
        'login': login,
        'redirect': '/web/login',
      };
    final answer = await http.Response.fromStream(
      await client.send(request).timeout(_timeout),
    ).timeout(_timeout);

    return _verdict(answer.body) ??
        _failure(_hasCaptcha(form.body) ? _captcha : _unconfirmed);
  }

  /// Odoo's own answer: the page it renders again after the form is sent holds
  /// an `alert-success` box, or an `alert-danger` one with the reason.
  ///
  /// The classes do not depend on the database's language, the texts do. Null
  /// when the page has neither.
  static Map<String, dynamic>? _verdict(String html) {
    final match = RegExp(
      r'''class\s*=\s*["'][^"']*\balert-(success|danger)\b[^"']*["'][^>]*>(.*?)</(?:p|div)>''',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html);
    if (match == null) return null;
    if (match.group(1)!.toLowerCase() == 'success') {
      return {'success': true, 'message': _sent};
    }
    final reason = _plainText(match.group(2)!);
    return _failure(reason.isEmpty ? _unconfirmed : reason);
  }

  static Map<String, dynamic> _failure(String message) => {
    'success': false,
    'message': message,
  };

  static String _plainText(String html) => html
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp('&quot;|&#34;'), '"')
      .replaceAll(RegExp('&#39;|&#x27;'), "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// The form's `csrf_token`, whatever the attribute order.
  static String? _csrfToken(String html) {
    final input = RegExp(
      r'''<input[^>]*name=["']csrf_token["'][^>]*>''',
      caseSensitive: false,
    ).firstMatch(html)?.group(0);
    if (input == null) return null;
    return RegExp(r'''value=["']([^"']+)["']''').firstMatch(input)?.group(1);
  }

  static bool _hasCaptcha(String html) {
    final page = html.toLowerCase();
    return page.contains('recaptcha') || page.contains('cf-turnstile');
  }

  /// GETs [url] and follows its redirects by hand, so that the cookies set on
  /// the way end up in [cookies].
  static Future<http.Response> _get(
    http.Client client,
    String url,
    Map<String, String> cookies,
  ) async {
    var current = Uri.parse(url);
    for (var hop = 0; hop < 6; hop++) {
      final request = http.Request('GET', current)
        ..followRedirects = false
        ..headers.addAll(_headers(cookies));
      final response = await http.Response.fromStream(
        await client.send(request).timeout(_timeout),
      ).timeout(_timeout);
      cookies.addAll(_cookiesOf(response));

      final location = response.headers['location'];
      if (response.statusCode < 300 ||
          response.statusCode >= 400 ||
          location == null) {
        return response;
      }
      current = current.resolve(location);
    }
    throw http.ClientException('Too many redirects', current);
  }

  /// Odoo serves these pages through its website, which varies its answer by
  /// browser and accepted types.
  static Map<String, String> _headers(Map<String, String> cookies) => {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/114.0.0.0 Mobile Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml',
    'Accept-Language': 'en-US,en;q=0.5',
    if (cookies.isNotEmpty)
      'Cookie': cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
  };

  /// The name and value of each cookie in the combined `Set-Cookie` header.
  static Map<String, String> _cookiesOf(http.Response response) => {
    for (final match in RegExp(
      r'(?:^|,\s*)([^=;,\s]+)=([^;,\r\n]*)',
    ).allMatches(response.headers['set-cookie'] ?? ''))
      match.group(1)!: match.group(2)!.trim(),
  };

  static String _baseUrl(String serverUrl) {
    var url = serverUrl.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    return url.replaceFirst(RegExp(r'/+$'), '');
  }

  /// Whether [email] is written like an email address.
  static bool isValidEmail(String email) {
    return RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    ).hasMatch(email);
  }
}
