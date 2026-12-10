import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tarepair/student/models/report_draft.dart';
import 'package:tarepair/student/providers/student_report_provider.dart';
import 'package:tarepair/student/screens/report_issue_screen.dart';
import 'package:tarepair/student/services/report_local_db.dart';

class MemoryLocalDb extends ReportLocalDb {
  MemoryLocalDb() : super.forTesting();

  ReportDraft? saved;

  @override
  Future<ReportDraft?> getFormDraft() async => saved;

  @override
  Future<void> saveFormDraft(ReportDraft draft) async => saved = draft;

  @override
  Future<void> clearFormDraft() async => saved = null;

  @override
  Future<List<ReportDraft>> getOutbox() async => [];
}

void useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 1.5;
  addTearDown(tester.view.reset);
}

Widget buildForm(MemoryLocalDb db) {
  return ChangeNotifierProvider(
    create: (_) => StudentReportProvider(localDb: db),
    child: const MaterialApp(home: ReportIssueScreen()),
  );
}

void main() {
  testWidgets('empty form shows validation messages', (tester) async {
    useTallScreen(tester);
    await tester.pumpWidget(buildForm(MemoryLocalDb()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Submit Report'));
    await tester.pumpAndSettle();

    expect(find.text('Please choose a category'), findsOneWidget);
    expect(find.text('Please choose a block or place'), findsOneWidget);
    expect(find.text('Please enter the room or area'), findsOneWidget);
  });

  testWidgets('short title and description are rejected', (tester) async {
    useTallScreen(tester);
    await tester.pumpWidget(buildForm(MemoryLocalDb()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(1), 'Bad');
    await tester.enterText(find.byType(TextFormField).at(2), 'Broken');
    await tester.tap(find.text('Submit Report'));
    await tester.pumpAndSettle();

    expect(find.text('Title must be at least 5 characters'), findsOneWidget);
    expect(
      find.text('Please add a bit more detail (10+ characters)'),
      findsOneWidget,
    );
  });

  testWidgets('saved draft is restored into the form', (tester) async {
    final db = MemoryLocalDb()
      ..saved = ReportDraft(
        category: 'Plumbing',
        place: 'Block B',
        room: 'Room B105',
        title: 'Leaking tap',
        description: 'Water keeps dripping from the tap.',
        updatedAt: DateTime(2026, 12, 9),
      );
    await tester.pumpWidget(buildForm(db));
    await tester.pumpAndSettle();

    expect(find.text('Leaking tap'), findsOneWidget);
    expect(find.text('Room B105'), findsOneWidget);
    expect(find.text('Your unfinished report was restored.'), findsOneWidget);
  });
}
