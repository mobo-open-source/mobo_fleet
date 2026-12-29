import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/exceptions/app_exceptions.dart';
import 'package:mobo_projects/core/services/odoo_session_manager.dart';

/// The portal-user gate decides whether a correctly authenticated account is
/// allowed into the app. Both halves of it fail *open* on purpose — a
/// malformed or unexpected server response must degrade to "let them in",
/// never to "lock them out" — so these tests pin that asymmetry down.
void main() {
  group('isPortalUserRead', () {
    test('rejects a user whose share flag is true', () {
      expect(
        OdooSessionManager.isPortalUserRead([
          {'id': 7, 'share': true},
        ]),
        isTrue,
      );
    });

    test('admits an internal user', () {
      expect(
        OdooSessionManager.isPortalUserRead([
          {'id': 7, 'share': false},
        ]),
        isFalse,
      );
    });

    test('admits when the response is empty, malformed or missing the key', () {
      /// Each of these is a server answering in a shape the read didn't ask
      /// for. None of them is evidence of a portal account, so none may
      /// block the login.
      expect(OdooSessionManager.isPortalUserRead(const []), isFalse);
      expect(OdooSessionManager.isPortalUserRead(null), isFalse);
      expect(OdooSessionManager.isPortalUserRead('unexpected'), isFalse);
      expect(
        OdooSessionManager.isPortalUserRead([
          {'id': 7},
        ]),
        isFalse,
      );
      expect(
        OdooSessionManager.isPortalUserRead([
          {'id': 7, 'share': null},
        ]),
        isFalse,
      );
    });

    test('treats a truthy non-boolean share value as internal', () {
      /// Guards the strict `== true`: Odoo sends a real boolean, so anything
      /// else is a shape this code does not claim to understand.
      expect(
        OdooSessionManager.isPortalUserRead([
          {'id': 7, 'share': 1},
        ]),
        isFalse,
      );
      expect(
        OdooSessionManager.isPortalUserRead([
          {'id': 7, 'share': 'true'},
        ]),
        isFalse,
      );
    });
  });

  group('isPortalSessionInfo', () {
    test('rejects when the server says the user is not internal', () {
      expect(
        OdooSessionManager.isPortalSessionInfo(const {
          'uid': 7,
          'is_internal_user': false,
        }),
        isTrue,
      );
    });

    test('admits an internal user', () {
      expect(
        OdooSessionManager.isPortalSessionInfo(const {
          'uid': 7,
          'is_internal_user': true,
        }),
        isFalse,
      );
    });

    test('admits when the server omits the flag', () {
      /// `is_internal_user` only appears from Odoo 16. An older server simply
      /// doesn't answer the question, which is not the same as answering
      /// "portal".
      expect(OdooSessionManager.isPortalSessionInfo(const {'uid': 7}), isFalse);
      expect(
        OdooSessionManager.isPortalSessionInfo(const {
          'uid': 7,
          'is_internal_user': null,
        }),
        isFalse,
      );
    });
  });

  group('PortalUserException', () {
    test('carries the shared wording by default', () {
      /// The dialog and the inline error both render this string; if they
      /// ever stop agreeing, it will be because this constant was bypassed.
      expect(
        PortalUserException().message,
        PortalUserException.portalUserMessage,
      );
      expect(
        PortalUserException.portalUserMessage,
        contains('internal user account'),
      );
    });

    test('is an AuthException so existing auth handling still catches it', () {
      expect(PortalUserException(), isA<AuthException>());
    });
  });
}
