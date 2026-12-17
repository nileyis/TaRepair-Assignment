import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tarepair/navigation/admin_workspace.dart';
import 'package:tarepair/theme/app_theme.dart';
import 'package:tarepair/admin/report_details.dart';
import 'package:tarepair/admin/reports_list.dart';
import 'package:tarepair/models/report.dart';
import 'package:tarepair/services/admin_service.dart';

class TestAdminService extends AdminService {
  @override
  String? get currentAccountId => null;
  final changes = StreamController<void>.broadcast();
  String status = 'Pending';
  String lastSearch = '';
  int assignments = 0;
  int resolutions = 0;
  bool linkedGroup = false;
  int updatedMembers = 0;

  @override
  Stream<void> get reportChanges => changes.stream;

  @override
  Future<Report> report(String id) async => Report({
    'id': id,
    'reference': 'RPT-FIXTURE',
    'title': 'Faulty projector',
    'status': status,
    'location': 'Block A',
    'category': 'Electrical',
    'description': 'The projector does not power on.',
    'reporter_name': 'Demo Student',
    'updated_at': '2026-12-09T00:00:00Z',
    'created_at': '2026-12-09T00:00:00Z',
    if (status != 'Pending') ...{
      'priority': 'Medium',
      'team_id': 'test-team',
      'team_name': 'Electrical',
    },
    if (status == 'Resolved') 'completion_remarks': 'Projector replaced',
  });

  @override
  Future<List<Report>> reports(
    ReportFilter filter, {
    int page = 0,
    int pages = 1,
  }) async {
    lastSearch = filter.search;
    if (filter.status != 'All' && filter.status != status) return [];
    return [await report('fixture')];
  }

  @override
  Future<Data> statistics() async => {
    'total': 1,
    'pending': status == 'Pending' ? 1 : 0,
    'in_progress': status == 'In Progress' ? 1 : 0,
    'resolved': status == 'Resolved' ? 1 : 0,
    'overdue': 0,
    'urgent': 0,
  };

  @override
  Future<List<Data>> teams() async => [
    {
      'id': 'test-team',
      'name': 'Electrical',
      'active_count': 0,
      'overdue_count': 0,
    },
  ];

  @override
  Future<List<Data>> activity({String? reportId}) async => [];

  @override
  Future<List<Report>> linkedReports(String id) async =>
      linkedGroup ? [await report('fixture'), await report('fixture-2')] : [];

  @override
  Future<void> assign(
    Report report,
    String team,
    String priority,
    DateTime date,
    String remarks,
    String reason,
  ) async {
    expect(team, 'test-team');
    assignments++;
    status = 'In Progress';
  }

  @override
  Future<void> update(
    Report report,
    bool resolve,
    String remarks,
    XFile? image, {
    List<Report> linked = const [],
  }) async {
    expect(resolve, isTrue);
    expect(
      remarks,
      linkedGroup
          ? 'Projector replaced\nAdmin checks: all linked issues reviewed; completion confirmed for every active member.'
          : 'Projector replaced\nAdmin checks: scope reviewed; completion confirmed.',
    );
    expect(linked.length, linkedGroup ? 2 : 0);
    updatedMembers = linked.length;
    resolutions++;
    status = 'Resolved';
  }
}

void main() {
  testWidgets('Dashboard status selection opens the filtered reports list', (
    tester,
  ) async {
    final service = TestAdminService();
    addTearDown(service.changes.close);
    await tester.binding.setSurfaceSize(const Size(393, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AdminWorkspace(
          service: service,
          profile: const {'full_name': 'Demo Administrator'},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Welcome, Demo Administrator'), findsOneWidget);
    final pendingTile = find.byKey(const ValueKey('dashboard-kpi-Pending'));

    await tester.scrollUntilVisible(
      pendingTile,
      120,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.pumpAndSettle();

    expect(pendingTile, findsOneWidget);

    await Scrollable.ensureVisible(tester.element(pendingTile), alignment: 0.5);

    await tester.pumpAndSettle();

    expect(pendingTile.hitTestable(), findsOneWidget);
    await tester.tap(pendingTile);
    await tester.pumpAndSettle();
    expect(find.text('Pending (1)'), findsOneWidget);
    final pending = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, 'Pending (1)'),
    );
    expect(pending.selected, isTrue);
    expect(find.text('Faulty projector'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'projector');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Home'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('MAINTENANCE COMMAND CENTRE'),
      -150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('MAINTENANCE COMMAND CENTRE'), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Reports'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'projector',
    );
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pending (1)'))
          .selected,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Operations tabs open real data views', (tester) async {
    final service = TestAdminService()..status = 'In Progress';
    addTearDown(service.changes.close);
    await tester.binding.setSurfaceSize(const Size(393, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AdminWorkspace(
          service: service,
          profile: const {'full_name': 'Demo Administrator'},
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final (tab, title) in [
      ('Departments', 'Departments'),
      ('Analytics', 'Analytics'),
    ]) {
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, title), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Report filters and foreground changes update the report list', (
    tester,
  ) async {
    final service = TestAdminService();
    addTearDown(service.changes.close);
    await tester.pumpWidget(
      MaterialApp(
        home: ReportsList(service: service, initialStatus: 'Pending'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Faulty projector'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'projector');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(service.lastSearch, 'projector');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    service.status = 'In Progress';
    service.changes.add(null);
    await tester.pumpAndSettle();
    expect(find.text('No matching reports.'), findsOneWidget);
    expect(find.text('Pending (0)'), findsOneWidget);
  });

  testWidgets('Assignment and resolution refresh report details on return', (
    tester,
  ) async {
    final service = TestAdminService();
    addTearDown(service.changes.close);
    await tester.binding.setSurfaceSize(const Size(520, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: ReportDetails(service: service, reportId: 'fixture'),
      ),
    );
    await tester.pumpAndSettle();

    final assign = find.text('Assign maintenance');
    await tester.tap(assign.hitTestable().last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Electrical').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select target completion date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Assign maintenance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(service.assignments, 1);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    final update = find.text('Update status');
    await tester.tap(update);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resolve'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Projector replaced');
    final scopeCheck = find.widgetWithText(
      CheckboxListTile,
      'I reviewed the original issue',
    );
    await tester.ensureVisible(scopeCheck);
    await tester.tap(scopeCheck);
    await tester.pumpAndSettle();

    final outcomeCheck = find.widgetWithText(
      CheckboxListTile,
      'I confirmed completion',
    );
    await tester.ensureVisible(outcomeCheck);
    await tester.tap(outcomeCheck);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Resolve report'));
    await tester.tap(find.text('Resolve report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(service.resolutions, 1);
    expect(find.text('Update status'), findsNothing);
    expect(find.text('Resolution summary'), findsOneWidget);
  });

  testWidgets('Linked report resolution sends all group members in one update', (
    tester,
  ) async {
    final service = TestAdminService()
      ..status = 'In Progress'
      ..linkedGroup = true;
    addTearDown(service.changes.close);
    await tester.binding.setSurfaceSize(const Size(520, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: ReportDetails(service: service, reportId: 'fixture')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Linked maintenance group'), findsOneWidget);
    expect(find.text('Edit assignment'), findsNothing);
    await tester.tap(find.text('Update linked group (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resolve'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Projector replaced');
    final scope = find.widgetWithText(
      CheckboxListTile, 'I reviewed every linked issue',
    );
    await tester.ensureVisible(scope);
    await tester.tap(scope);
    await tester.pumpAndSettle();
    final outcome = find.widgetWithText(
      CheckboxListTile, 'I confirmed completion for every linked report',
    );
    await tester.ensureVisible(outcome);
    await tester.tap(outcome);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Resolve all linked reports'));
    await tester.tap(find.text('Resolve all linked reports'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(service.resolutions, 1);
    expect(service.updatedMembers, 2);
    expect(find.text('Resolved · Read-only history'), findsOneWidget);
  });
}
