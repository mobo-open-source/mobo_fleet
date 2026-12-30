import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/profile/pages/profile_detail_screen.dart';
import 'package:mobo_projects/features/profile/providers/profile_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A profile without a server: [answer] says what becomes of a save.
class _FakeProfile extends ProfileProvider {
  Map<String, dynamic> profile = {
    'name': 'Marc Demo',
    'email': 'marc@example.com',
    'phone': '100',
    'mobile': '200',
    'website': false,
    'function': 'Driver',
    'street': 'Office Road 1',
    'street2': false,
    'city': 'Brussels',
    'zip': '1000',
    'state_id': false,
    'country_id': [20, 'Belgium'],
    'partner_id': [3, 'Marc Demo'],
  };

  FutureOr<ProfileSaveResult> Function(Map<String, dynamic> changes) answer =
      (_) => ProfileSaveResult();
  final List<Map<String, dynamic>> saves = [];

  @override
  Map<String, dynamic>? get userData => profile;

  @override
  bool get canEditAddress => true;

  @override
  Future<Map<String, dynamic>?> loadRelatedCompany() async => null;

  @override
  Future<void> loadCountries() async {}

  @override
  Future<void> loadStates(int countryId) async {}

  @override
  Future<ProfileSaveResult> save(Map<String, dynamic> changes) async {
    saves.add(changes);
    return answer(changes);
  }

  void loadedAgain(Map<String, dynamic> values) {
    profile = {...profile, ...values};
    notifyListeners();
  }
}

ProfileSaveResult _refused(Map<String, dynamic> change, String reason) =>
    ProfileSaveResult()
      ..refused.add(ProfileRefusal(change, reason, byOdoo: true));

void main() {
  late _FakeProfile provider;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester) async {
    provider = _FakeProfile();
    await tester.pumpWidget(
      ChangeNotifierProvider<ProfileProvider>(
        create: (_) => provider,
        child: const MaterialApp(home: ProfileDetailScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> edit(WidgetTester tester) async {
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
  }

  Finder field(String text) => find.widgetWithText(TextFormField, text);

  testWidgets('a refused change shows why and keeps what was typed', (
    tester,
  ) async {
    await open(tester);
    provider.answer = (changes) => _refused(changes, 'Ask HR to do this.');
    await edit(tester);
    await tester.enterText(field('100'), '555');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(provider.saves, [
      {'phone': '555'},
    ]);
    expect(find.text('Phone: Ask HR to do this.'), findsOneWidget);
    expect(find.text('Profile updated successfully'), findsNothing);
    expect(field('555'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('a change that waits is not called updated', (tester) async {
    await open(tester);
    provider.answer = (changes) => ProfileSaveResult()..waiting.addAll(changes);
    await edit(tester);
    await tester.enterText(field('100'), '555');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Saved on this device'), findsOneWidget);
    expect(find.text('Profile updated successfully'), findsNothing);
    expect(find.text('Edit'), findsOneWidget);
  });

  testWidgets('values that are newer in Odoo are not written back', (
    tester,
  ) async {
    await open(tester);
    provider.answer = (changes) => ProfileSaveResult()..saved.addAll(changes);

    /// Loaded after the page was opened, and once more during the edit.
    provider.loadedAgain({'email': 'newer@example.com'});
    await edit(tester);
    expect(field('newer@example.com'), findsOneWidget);
    provider.loadedAgain({'function': 'Manager'});
    await tester.pump();
    await tester.enterText(field('100'), '555');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(provider.saves, [
      {'phone': '555'},
    ]);
    expect(find.text('Profile updated successfully'), findsOneWidget);
  });

  group('the address', () {
    Future<void> openAddress(WidgetTester tester) async {
      await open(tester);
      await edit(tester);
      final address = find.textContaining('Office Road 1');
      await tester.ensureVisible(address);
      await tester.pumpAndSettle();
      await tester.tap(address);
      await tester.pumpAndSettle();
      expect(find.text('Edit Address'), findsOneWidget);
    }

    Future<void> saveAddress(WidgetTester tester) async {
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Save'),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('is sent with only the changed parts', (tester) async {
      await openAddress(tester);
      provider.answer = (changes) => ProfileSaveResult()..saved.addAll(changes);
      await tester.enterText(field('Office Road 1'), 'Office Road 2');
      await saveAddress(tester);

      expect(provider.saves, [
        {'street': 'Office Road 2'},
      ]);
      expect(find.text('Edit Address'), findsNothing);
      expect(find.text('Address updated successfully'), findsOneWidget);
    });

    testWidgets('stays open with the reason when it is refused', (
      tester,
    ) async {
      await openAddress(tester);
      provider.answer = (changes) => _refused(changes, 'Not for you.');
      await tester.enterText(field('Office Road 1'), 'Office Road 2');
      await saveAddress(tester);

      expect(find.text('Edit Address'), findsOneWidget);
      expect(find.text('Not for you.'), findsOneWidget);
      expect(field('Office Road 2'), findsOneWidget);
    });

    testWidgets('keeps its country when the list could not be loaded', (
      tester,
    ) async {
      await openAddress(tester);
      expect(find.text('Belgium'), findsOneWidget);
      await saveAddress(tester);
      expect(provider.saves, isEmpty);
    });
  });
}
