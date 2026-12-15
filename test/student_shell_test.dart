import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarepair/student/models/report_draft.dart';
import 'package:tarepair/student/providers/student_report_provider.dart';
import 'package:tarepair/student/screens/notifications_screen.dart';
import 'package:tarepair/student/screens/settings_screen.dart';
import 'package:tarepair/student/screens/student_shell.dart';
import 'package:tarepair/student/services/report_local_db.dart';

class _MemoryLocalDb extends ReportLocalDb {
  _MemoryLocalDb() : super.forTesting();

  @override
  Future<ReportDraft?> getFormDraft() async => null;

  @override
  Future<List<ReportDraft>> getOutbox() async => [];
}

Widget _buildStudentShell() {
  return ChangeNotifierProvider(
    create: (_) => StudentReportProvider(localDb: _MemoryLocalDb()),
    child: const MaterialApp(home: StudentShell()),
  );
}

Finder _tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      anonKey: 'test-key',
    );
  });

  testWidgets('student shell opens on the dashboard', (tester) async {
    await tester.pumpWidget(_buildStudentShell());
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Report • Track • Maintain'), findsOneWidget);
    expect(find.text('Report an Issue'), findsOneWidget);
  });

  testWidgets('student can navigate to reports and report form', (
    tester,
  ) async {
    await tester.pumpWidget(_buildStudentShell());
    await tester.pumpAndSettle();

    await tester.tap(_tab('My Reports'));
    await tester.pumpAndSettle();
    expect(find.text('No reports found'), findsOneWidget);

    await tester.tap(_tab('Report'));
    await tester.pumpAndSettle();
    expect(find.text('Select a category'), findsOneWidget);
    expect(find.text('Report an Issue'), findsOneWidget);
  });

  testWidgets('student can open notifications and settings', (tester) async {
    await tester.pumpWidget(_buildStudentShell());
    await tester.pumpAndSettle();

    expect(_tab('Profile'), findsOneWidget);

    expect(_tab('Alerts'), findsNothing);
    expect(_tab('Notifications'), findsNothing);
    expect(find.byTooltip('Sign out'), findsOneWidget);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NotificationsScreen),
        matching: find.text('Notifications'),
      ),
      findsOneWidget,
    );

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    await tester.tap(_tab('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(StudentSettingsScreen), findsOneWidget);
    expect(
      find.text('Choose which updates you would like to receive.'),
      findsOneWidget,
    );
  });
}
