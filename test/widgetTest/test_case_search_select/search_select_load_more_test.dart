import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_select_field.dart';

void main() {
  Widget host({
    required bool open,
    required List<String> items,
    VoidCallback? onLoadMore,
    bool loadingMore = false,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: MoboSearchSelectField<String>(
            subText: 'Services',
            controller: TextEditingController(),
            onFieldTap: () {},
            onSearch: (_) {},
            hintText: 'Select',
            dropdownIcon: const [],
            showDropdown: open,
            isLoading: false,
            items: items,
            titleBuilder: (s) => s,
            onItemTap: (_) {},
            isDarkTheme: false,
            onLoadMore: onLoadMore,
            isLoadingMore: loadingMore,
          ),
        ),
      ),
    );
  }

  final twenty = [for (var i = 0; i < 20; i++) 'Type $i'];

  testWidgets('asks for more when scrolled to the end of the results', (
    tester,
  ) async {
    var loadMore = 0;
    await tester.pumpWidget(
      host(open: false, items: twenty, onLoadMore: () => loadMore++),
    );
    await tester.pumpWidget(
      host(open: true, items: twenty, onLoadMore: () => loadMore++),
    );
    await tester.pumpAndSettle();
    expect(find.text('Type 0'), findsOneWidget);
    expect(loadMore, 0, reason: 'not at the end yet');

    await tester.fling(find.text('Type 0'), const Offset(0, -3000), 3000);
    await tester.pumpAndSettle();

    expect(loadMore, greaterThan(0));
  });

  testWidgets('shows a spinner row after the last result while loading more', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(open: false, items: twenty, onLoadMore: () {}),
    );
    await tester.pumpWidget(
      host(open: true, items: twenty, onLoadMore: () {}, loadingMore: true),
    );
    await tester.pump();
    await tester.pump();

    await tester.fling(find.text('Type 0'), const Offset(0, -3000), 3000);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('without onLoadMore the list just ends', (tester) async {
    await tester.pumpWidget(host(open: false, items: twenty));
    await tester.pumpWidget(host(open: true, items: twenty));
    await tester.pumpAndSettle();

    await tester.fling(find.text('Type 0'), const Offset(0, -3000), 3000);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
