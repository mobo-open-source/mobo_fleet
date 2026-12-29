import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/shared/widgets/forms/mobo_search_dropdown_field.dart';

void main() {
  List<String> page(int from, int count) => [
    for (var i = from; i < from + count; i++) 'Item $i',
  ];

  Future<void> open(
    WidgetTester tester, {
    required Future<List<String>> Function(String) search,
    Future<List<String>> Function(String, int)? more,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: MoboSearchDropdownField<String>(
              label: 'Vehicle',
              isDark: false,
              displayText: (s) => s,
              onChanged: (_) {},
              remoteSearch: search,
              remoteSearchMore: more,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
  }

  /// Moves the suggestions list to its very end. Driven through the list's
  /// own scroll position (the popup sits in an overlay, so a pointer fling
  /// aimed at a row doesn't reliably reach it in a test).
  Future<void> scrollToEnd(WidgetTester tester) async {
    final list = find.byType(Scrollable).last;
    final position = tester.state<ScrollableState>(list).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('scrolling to the end fetches the next page at offset 20', (
    tester,
  ) async {
    final calls = <List<Object?>>[];
    await open(
      tester,
      search: (q) async => page(0, 20),
      more: (q, offset) async {
        calls.add([q, offset]);
        return page(offset, 5);
      },
    );
    expect(find.text('Item 0'), findsOneWidget);
    expect(calls, isEmpty);

    await scrollToEnd(tester);

    expect(calls, isNotEmpty);
    expect(calls.first, ['', 20]);

    /// The appended page is part of the list now.
    await scrollToEnd(tester);
    expect(find.text('Item 24'), findsOneWidget);
  });

  testWidgets('stops asking after a short page', (tester) async {
    var calls = 0;
    await open(
      tester,
      search: (q) async => page(0, 20),
      more: (q, offset) async {
        calls++;
        return page(offset, 5);
      },
    );

    await scrollToEnd(tester);
    await scrollToEnd(tester);
    await scrollToEnd(tester);

    expect(calls, 1, reason: '5 < 20 means that was the last page');
  });

  testWidgets('a first page shorter than a page never asks for more', (
    tester,
  ) async {
    var calls = 0;
    await open(
      tester,
      search: (q) async => page(0, 3),
      more: (q, offset) async {
        calls++;
        return const [];
      },
    );

    expect(find.text('Item 2'), findsOneWidget);
    await scrollToEnd(tester);

    expect(calls, 0);
  });

  testWidgets('without remoteSearchMore the list just ends', (tester) async {
    await open(tester, search: (q) async => page(0, 20));

    await scrollToEnd(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
