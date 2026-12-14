import '../models/report.dart';
import 'admin_decision_rules.dart';
import 'admin_service.dart';

class DecisionReport {
  const DecisionReport(this.report, this.signals, this.triage, this.votes);
  final Report report;
  final Data signals;
  final TriageResult triage;
  final int votes;

  double? get latitude => (signals['latitude'] as num?)?.toDouble();
  double? get longitude => (signals['longitude'] as num?)?.toDouble();
  bool get hasLocation {
    final lat = latitude;
    final lon = longitude;
    return lat != null &&
        lon != null &&
        lat.isFinite &&
        lon.isFinite &&
        lat.abs() <= 90 &&
        lon.abs() <= 180;
  }
}

class DecisionSnapshot {
  const DecisionSnapshot(this.rows, this.teams, this.fetchedAt);
  final List<DecisionReport> rows;
  final List<Data> teams;
  final DateTime fetchedAt;

  List<DecisionReport> get active {
    final list = rows.where((r) => r.report.status != 'Resolved').toList();
    list.sort((a, b) {
      final urgency = priorities
          .indexOf(b.triage.priority)
          .compareTo(priorities.indexOf(a.triage.priority));
      if (urgency != 0) return urgency;
      final score = b.triage.score.compareTo(a.triage.score);
      if (score != 0) return score;
      return '${a.report.data['created_at']}'.compareTo(
        '${b.report.data['created_at']}',
      );
    });
    return list;
  }

  Map<String, int> get categoryCounts => {
    for (final category in categories)
      category: rows.where((r) => r.report.category == category).length,
    'Other': rows.where((r) => !categories.contains(r.report.category)).length,
  };

  Data get aggregates => {
    'total': rows.length,
    'active': active.length,
    'urgent': active.where((r) => r.triage.priority == 'Urgent').length,
    'recurring': recurringIssues(rows.map((r) => r.report)).length,
    'categories': categoryCounts,
    'report_summaries': [
      for (final item in active.take(60))
        {
          'reference': item.report.reference,
          'category': categories.contains(item.report.category)
              ? item.report.category
              : 'Other',
          'status': item.report.status,
          'recommended_priority': item.triage.priority,
        },
    ],
  };
}

class AdminDecisionService {
  const AdminDecisionService(this.service);
  final AdminService service;

  Future<DecisionSnapshot> load() async {
    final profile = await service.adminProfile();
    if (profile == null || profile['is_active'] == false) {
      throw StateError('Active administrator access required');
    }
    final now = DateTime.now().toUtc();
    final rows = await service.reports(
      ReportFilter(
        from: campusNow().subtract(const Duration(days: 89)),
        to: campusNow(),
      ),
      pages: 30,
    );
    final teams = await service.teams();
    final unique = {for (final report in rows) report.id: report};
    final ids = unique.keys.toList();
    final signals = <String, Data>{};
    final hints = <String, int>{};

    for (var start = 0; start < ids.length; start += 60) {
      final batch = ids.skip(start).take(60).toList();
      final raw = await service.client
          .from('reports')
          .select(
            'id,created_at,is_safety_risk,blocks_room_use,'
            'is_getting_worse,latitude,longitude',
          )
          .inFilter('id', batch)
          .timeout(AdminService.timeout);
      for (final row in raw) {
        signals[row['id'] as String] = row;
      }
      final counts = await service.client
          .from('report_priority_hints')
          .select('report_id,confirmations')
          .inFilter('report_id', batch)
          .timeout(AdminService.timeout);
      for (final row in counts) {
        hints[row['report_id'] as String] = (row['confirmations'] as num)
            .toInt();
      }
    }
    if (service.client.auth.currentUser?.id != profile['id']) {
      throw StateError('Administrator session changed');
    }

    return DecisionSnapshot(
      [
        for (final report in unique.values)
          if (signals.containsKey(report.id) && hints.containsKey(report.id))
            DecisionReport(
              report,
              signals[report.id]!,
              assessReport(
                signals[report.id]!,
                now: now,
                confirmations: hints[report.id]!,
                overdue: report.overdue,
              ),
              hints[report.id]!,
            ),
      ],
      teams,
      now,
    );
  }

  Future<TriageResult> assess(Report report) async {
    final profile = await service.adminProfile();
    if (profile == null || profile['is_active'] == false) {
      throw StateError('Active administrator access required');
    }
    final signals = await service.client
        .from('reports')
        .select('created_at,is_safety_risk,blocks_room_use,is_getting_worse')
        .eq('id', report.id)
        .single()
        .timeout(AdminService.timeout);
    final hints = await service.client
        .from('report_priority_hints')
        .select('confirmations')
        .eq('report_id', report.id)
        .single()
        .timeout(AdminService.timeout);
    if (service.client.auth.currentUser?.id != profile['id']) {
      throw StateError('Administrator session changed');
    }
    return assessReport(
      signals,
      now: DateTime.now().toUtc(),
      confirmations: (hints['confirmations'] as num).toInt(),
      overdue: report.overdue,
    );
  }
}
