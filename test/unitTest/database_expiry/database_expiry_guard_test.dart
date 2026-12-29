import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/core/services/database_expiry_guard.dart';

void main() {
  late DateTime clock;
  late int checks;
  late int signOuts;
  late int cleared;
  late bool expired;
  late bool signedIn;

  setUp(() {
    DatabaseExpiryGuard.reset();
    clock = DateTime.utc(2026, 11, 25, 12);
    checks = 0;
    signOuts = 0;
    cleared = 0;
    expired = true;
    signedIn = true;

    DatabaseExpiryGuard.nowOverride = () => clock;
    DatabaseExpiryGuard.isSignedInOverride = () async => signedIn;
    DatabaseExpiryGuard.checkOverride = () async {
      checks++;
      return expired;
    };
    DatabaseExpiryGuard.signOutOverride = () async {
      signOuts++;
    };
    DatabaseExpiryGuard.clearLoadedDataOverride = () =>
        () => cleared++;
  });

  tearDown(DatabaseExpiryGuard.reset);

  test('signs out when the database has expired', () async {
    await DatabaseExpiryGuard.onAppResumed();
    expect(checks, 1);
    expect(signOuts, 1);
    expect(cleared, 1, reason: 'nothing of the account stays loaded');
  });

  test('stays signed in when it has not expired', () async {
    expired = false;
    await DatabaseExpiryGuard.onAppResumed();
    expect(checks, 1);
    expect(signOuts, 0);
  });

  test('stays signed in when the check throws (fail open)', () async {
    DatabaseExpiryGuard.checkOverride = () async {
      checks++;
      throw Exception('offline');
    };
    await DatabaseExpiryGuard.onAppResumed();
    expect(checks, 1);
    expect(signOuts, 0);
  });

  test('a second call within 30 s does not re-ask; one at 30 s does', () async {
    expired = false;
    await DatabaseExpiryGuard.onAppResumed();
    expect(checks, 1);

    clock = clock.add(const Duration(seconds: 29));
    await DatabaseExpiryGuard.onAppResumed();
    expect(checks, 1, reason: 'throttled inside the 30 s window');

    clock = clock.add(const Duration(seconds: 1));
    await DatabaseExpiryGuard.onAppResumed();
    expect(checks, 2, reason: 'exactly 30 s after the last check started');
  });

  test('ignoreRecentCheck bypasses the throttle', () async {
    expired = false;
    await DatabaseExpiryGuard.onAppResumed();
    await DatabaseExpiryGuard.onAppResumed(ignoreRecentCheck: true);
    expect(checks, 2);
  });

  test('a concurrent call is ignored', () async {
    expired = false;
    final first = DatabaseExpiryGuard.onAppResumed();
    final second = DatabaseExpiryGuard.onAppResumed();
    await Future.wait([first, second]);
    expect(checks, 1);
  });

  test('a throwing sign-out does not leave the guard stuck', () async {
    DatabaseExpiryGuard.signOutOverride = () async {
      signOuts++;
      throw Exception('storage failure');
    };
    await DatabaseExpiryGuard.onAppResumed();
    expect(signOuts, 1);

    /// Not stuck: a later call (past the throttle) still runs.
    clock = clock.add(const Duration(seconds: 31));
    await DatabaseExpiryGuard.onAppResumed();
    expect(checks, 2);
  });

  test('nobody signed in means nothing happens', () async {
    signedIn = false;
    await DatabaseExpiryGuard.onAppResumed();
    expect(checks, 0);
    expect(signOuts, 0);
  });
}
