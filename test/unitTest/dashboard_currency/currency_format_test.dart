import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_projects/features/dashboard/dashboard_page.dart';

void main() {
  group('formatCurrencyCompact', () {
    test('puts a symbol straight in front of the amount', () {
      expect(formatCurrencyCompact(r'$', 1190), r'$1.19K');
      expect(formatCurrencyCompact('€', 666), '€666');
      expect(formatCurrencyCompact('£', 1500000), '£1.5M');
    });

    test('a text-style symbol is separated from the digits', () {
      expect(formatCurrencyCompact('AED', 1010), 'AED 1.01K');
      expect(formatCurrencyCompact('Rs.', 250), 'Rs. 250');
    });

    test('a negative amount keeps its sign in front of the symbol', () {
      expect(formatCurrencyCompact(r'$', -5), r'-$5');
      expect(formatCurrencyCompact('AED', -1200), '-AED 1.2K');
    });

    test('a currency written behind the amount', () {
      expect(formatCurrencyCompact('€', 1190, symbolAfter: true), '1.19K €');
      expect(formatCurrencyCompact('€', -5, symbolAfter: true), '-5 €');
    });

    test('zero', () {
      expect(formatCurrencyCompact('₹', 0), '₹0');
    });
  });

  group('buildWidgetCostOverview', () {
    Future<void> pump(WidgetTester tester, {required bool isAmount}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => buildWidgetCostOverview(
                context: context,
                costOverviewCount: 100,
                costOverviewMainText: 'Fuel Cost',
                costOverviewSubText: 'Fuel expenses',
                color: Colors.blue,
                icon: HugeIcons.strokeRoundedProfile,
                isDarkTheme: false,
                isAmount: isAmount,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'an amount tile guesses no symbol while the currency is unknown',
      (tester) async {
        await pump(tester, isAmount: true);
        expect(find.text('100'), findsOneWidget);
      },
    );

    testWidgets('a count tile shows no currency symbol', (tester) async {
      await pump(tester, isAmount: false);
      expect(find.text('100'), findsOneWidget);
      expect(find.textContaining(r'$'), findsNothing);
    });
  });
}
