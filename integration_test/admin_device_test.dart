import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarepair/config/supabase_config.dart';
import 'package:tarepair/main.dart';
import 'package:tarepair/models/report.dart';
import 'package:tarepair/services/admin_service.dart';
import 'package:tarepair/services/admin_decision_service.dart';
import 'package:tarepair/services/admin_decision_rules.dart';
import 'package:tarepair/services/admin_local_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final service = AdminService();

  setUpAll(() async {
    await SupabaseConfig.initialize();
  });

  testWidgets('SQLite persistence and account isolation', (tester) async {
    final store = AdminLocalStore.instance;
    final account = 'test-${DateTime.now().microsecondsSinceEpoch}';
    final other = '$account-other';

    const report = Report({
      'id': 'integration-fixture',
      'updated_at': '2026-12-15T00:00:00Z',
    });

    const changedReport = Report({
      'id': 'integration-fixture',
      'updated_at': '2026-12-15T01:00:00Z',
    });

    try {
      await store.setBookmark(account, report.id, true);
      expect(await store.bookmarks(account), contains(report.id));
      expect(await store.bookmarks(other), isEmpty);

      await store.savePreferences(account, {'status': 'Pending'});
      expect((await store.preferences(account))['status'], 'Pending');
      expect(await store.preferences(other), isEmpty);

      await store.saveSnapshot(account, {'total': 7, 'active': 5});
      expect((await store.snapshot(account))?['total'], 7);
      expect(await store.snapshot(other), isNull);

      await store.saveAssignment(
        account: account,
        report: report,
        team: 'test-team',
        priority: 'High',
        deadline: campusNow(),
      );

      expect((await store.assignment(account, report))?['priority'], 'High');

      expect(await store.assignment(other, report), isNull);
      expect(await store.assignment(account, changedReport), isNull);

      await store.saveStatusDraft(account, report, true);
      expect(await store.statusDraft(account, report), isTrue);
      expect(await store.statusDraft(other, report), isNull);
      expect(await store.statusDraft(account, changedReport), isNull);

      await store.clear(account);

      expect(await store.bookmarks(account), isEmpty);
      expect(await store.preferences(account), isEmpty);
      expect(await store.snapshot(account), isNull);
      expect(await store.assignment(account, report), isNull);
      expect(await store.statusDraft(account, report), isNull);

      print('[PASS] SQLite storage, isolation and stale drafts');
    } finally {
      await store.clear(account);
      await store.clear(other);
    }
  });

  testWidgets('Live administrator access and dashboard statistics', (
    tester,
  ) async {
    final profile = await service.adminProfile();

    expect(
      profile,
      isNotNull,
      reason: 'An existing authenticated admin session is required.',
    );

    expect(profile!['role'], 'admin');
    expect(profile['is_active'], isNot(false));

    final stats = await service.statistics();

    final total = (stats['total'] as num).toInt();
    final pending = (stats['pending'] as num).toInt();
    final ongoing = (stats['in_progress'] as num).toInt();
    final resolved = (stats['resolved'] as num).toInt();

    expect(total, pending + ongoing + resolved);
    expect(pending, greaterThanOrEqualTo(0));
    expect(ongoing, greaterThanOrEqualTo(0));
    expect(resolved, greaterThanOrEqualTo(0));

    print('[PASS] Live administrator access and KPI consistency');
  });

  testWidgets('Live report management and filters', (tester) async {
    expect(await service.adminProfile(), isNotNull);

    final rows = await service.reports(const ReportFilter(), pages: 30);

    expect(rows.map((r) => r.id).toSet().length, rows.length);

    for (final status in statuses) {
      final filtered = await service.reports(
        ReportFilter(status: status),
        pages: 30,
      );

      expect(filtered.every((r) => r.status == status), isTrue);
    }

    final overdue = await service.reports(const ReportFilter(overdue: true));

    expect(overdue.every((r) => r.overdue), isTrue);

    if (rows.isNotEmpty) {
      final first = rows.first;
      final detail = await service.report(first.id);

      expect(detail.id, first.id);
      expect(detail.reference, first.reference);

      final search = await service.reports(
        ReportFilter(search: first.reference),
      );

      expect(search.any((r) => r.id == first.id), isTrue);

      await service.activity(reportId: first.id);
    }

    await service.activity();

    final teams = await service.teams();
    expect(teams, isNotEmpty);

    print('[PASS] Reports, filters, search, details and workload');
  });

  testWidgets('Live maintenance decision algorithms', (tester) async {
    expect(await service.adminProfile(), isNotNull);

    final data = await AdminDecisionService(service).load();

    final source = await service.reports(
      ReportFilter(
        from: campusNow().subtract(const Duration(days: 89)),
        to: campusNow(),
      ),
      pages: 30,
    );

    expect(
      data.rows.map((r) => r.report.id).toSet(),
      source.map((r) => r.id).toSet(),
      reason: 'Decision centre must not silently omit reports.',
    );

    expect(
      data.categoryCounts.values.fold<int>(0, (a, b) => a + b),
      data.rows.length,
    );

    for (final row in data.rows) {
      expect(row.triage.score, inInclusiveRange(0, 100));
      expect(priorities, contains(row.triage.priority));
      expect(row.triage.reasons, isNotEmpty);

      if (row.signals['is_safety_risk'] == true) {
        expect(row.triage.priority, 'Urgent');
      }
    }

    final active = data.active;

    expect(active.every((r) => r.report.status != 'Resolved'), isTrue);

    for (var i = 1; i < active.length; i++) {
      final previous = active[i - 1].triage;
      final current = active[i].triage;

      expect(
        priorities.indexOf(previous.priority),
        greaterThanOrEqualTo(priorities.indexOf(current.priority)),
      );

      if (previous.priority == current.priority) {
        expect(previous.score, greaterThanOrEqualTo(current.score));
      }
    }

    expect(targetDays('Urgent'), 0);
    expect(targetDays('High'), 1);
    expect(targetDays('Medium'), 3);
    expect(targetDays('Low'), 7);

    expect(aggregateCsv(data.categoryCounts), startsWith('Category,Reports'));

    print('[PASS] Live triage data, ranking, scoring and CSV');
  });

  testWidgets('Actual admin workspace and decision centre navigation', (
    tester,
  ) async {
    expect(await service.adminProfile(), isNotNull);

    await tester.pumpWidget(const TARepairApp());

    Future<void> untilVisible(Finder finder) async {
      for (var i = 0; i < 180; i++) {
        if (finder.evaluate().isNotEmpty) return;
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(finder, findsWidgets);
    }

    await untilVisible(find.text('MAINTENANCE COMMAND CENTRE'));

    final centre = find.text('Maintenance decision centre');
    await untilVisible(centre);
    await tester.ensureVisible(centre);
    await tester.tap(centre);
    await tester.pump();

    await untilVisible(find.text('Decision centre'));

    await untilVisible(find.textContaining('Last synchronized:'));

    expect(find.text('Retry online'), findsNothing);
    expect(tester.takeException(), isNull);

    print('[PASS] Actual admin routing and decision centre UI');
  });
}
