import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/utils/database_expiry.dart';
import 'package:mobo_projects/features/login/pages/login_layout.dart';
import 'package:mobo_projects/features/login/pages/server_setup_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LoginErrorDisplay', () {
    Future<void> pump(WidgetTester tester, String? error) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 280,
                child: LoginErrorDisplay(error: error),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('stays at its 40 px minimum for no / short messages', (
      tester,
    ) async {
      await pump(tester, null);
      expect(tester.getSize(find.byType(LoginErrorDisplay)).height, 40);

      /// Short enough to stay on one line even in the test font, which is far
      /// wider than the app's real one.
      await pump(tester, 'Network error');
      expect(tester.getSize(find.byType(LoginErrorDisplay)).height, 40);
      expect(tester.takeException(), isNull);
    });

    testWidgets('grows, without overflowing, for the expiry message', (
      tester,
    ) async {
      await pump(tester, DatabaseExpiredException.message);

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(LoginErrorDisplay)).height,
        greaterThan(40),
      );
      expect(find.text(DatabaseExpiredException.message), findsOneWidget);
    });
  });

  group('ServerSetupScreen', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<void> pumpScreen(WidgetTester tester, {String? initial}) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(home: ServerSetupScreen(initialErrorMessage: initial)),
      );
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('shows the initial error on arrival', (tester) async {
      await pumpScreen(tester, initial: DatabaseExpiredException.message);

      expect(find.text(DatabaseExpiredException.message), findsOneWidget);
    });

    testWidgets('drops it when the server URL is edited', (tester) async {
      await pumpScreen(tester, initial: DatabaseExpiredException.message);
      expect(find.text(DatabaseExpiredException.message), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'odoo.example.com');
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text(DatabaseExpiredException.message), findsNothing);
    });
  });
}
