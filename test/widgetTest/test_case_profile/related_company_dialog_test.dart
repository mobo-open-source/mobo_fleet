import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_projects/features/profile/widgets/related_company_dialog.dart';

/// The company search: the newest text wins, and a failure is not "none found".
void main() {
  Future<void> open(
    WidgetTester tester,
    Future<List<Map<String, dynamic>>> Function(String text) search,
  ) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: RelatedCompanyDialog(search: search)),
    ),
  );

  testWidgets('a slow answer to an older text is dropped', (tester) async {
    final answers = <String, Completer<List<Map<String, dynamic>>>>{};
    await open(tester, (text) => (answers[text] = Completer()).future);

    await tester.enterText(find.byType(TextField), 'Azure');
    await tester.pump(const Duration(milliseconds: 100));

    /// Before the new text is even searched for.
    answers['']!.complete([
      {'id': 1, 'name': 'Everything'},
    ]);
    await tester.pump();
    expect(find.text('Everything'), findsNothing);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), 'Azure Int');
    await tester.pump(const Duration(milliseconds: 500));
    answers['Azure Int']!.complete([
      {'id': 2, 'name': 'Azure Interior'},
    ]);
    await tester.pump();
    answers['Azure']!.complete([
      {'id': 3, 'name': 'Azure Coast'},
    ]);
    await tester.pump();

    expect(find.text('Azure Interior'), findsOneWidget);
    expect(find.text('Azure Coast'), findsNothing);
  });

  testWidgets('a failed search says why and can be tried again', (
    tester,
  ) async {
    var works = false;
    await open(tester, (_) async {
      if (!works) throw Exception('Something is wrong here');
      return [
        {'id': 2, 'name': 'Azure Interior'},
      ];
    });
    await tester.pump();
    expect(find.text('Something is wrong here.'), findsOneWidget);
    expect(find.text('No companies found'), findsNothing);

    works = true;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Azure Interior'), findsOneWidget);
  });
}
