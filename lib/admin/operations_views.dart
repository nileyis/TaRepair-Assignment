import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_service.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_widgets.dart';

class OperationsView extends StatefulWidget {
  const OperationsView({
    super.key,
    required this.service,
    required this.mode,
    this.active = true,
  });

  final AdminService service;
  final int mode;
  final bool active;

  @override
  State<OperationsView> createState() => _OperationsViewState();
}

class _OperationsViewState extends State<OperationsView>
    with VisibleRefresh<OperationsView> {
  Future<List<Report>>? reports;
  bool stale = false;
  int request = 0;
  List<Data> departments = [];
  int period = 30;

  @override
  Stream<void> get reportChanges => widget.service.reportChanges;

  @override
  void initState() {
    super.initState();
    if (widget.active) reports = load();
  }

  @override
  bool get refreshEnabled => widget.active;

  @override
  void didUpdateWidget(covariant OperationsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) refreshVisibleData();
  }

  Future<List<Report>> load() async {
    if (widget.mode == 2) {
      departments = await widget.service.teams();
      return [];
    }
    final rows = <Report>[];
    final ids = <String>{};
    final filter = ReportFilter(
      from: campusNow().subtract(Duration(days: period - 1)),
      to: campusNow(),
    );
    for (var page = 0; ; page++) {
      final batch = await widget.service.reports(filter, page: page);
      rows.addAll(batch.where((r) => ids.add(r.id)));
      if (batch.length < AdminService.pageSize) return rows;
    }
  }

  @override
  Future<void> refreshVisibleData() async {
    if (!mounted) return;
    final token = ++request;
    final next = load();
    if (reports == null) {
      setState(() {
        reports = next;
      });
    }
    try {
      final result = await next;
      if (mounted && token == request)
        setState(() {
          reports = Future.value(result);
          stale = false;
        });
    } catch (_) {
      if (mounted && token == request) setState(() => stale = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.mode) {
      2 => 'Departments',
      _ => 'Analytics',
    };
    if (reports == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        top: false,
        child: FutureBuilder<List<Report>>(
          future: reports,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return ErrorState(refreshVisibleData);
            }
            final rows = snapshot.data!;
            return RefreshIndicator(
              onRefresh: refreshVisibleData,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  if (stale) StaleDataNotice(refreshVisibleData),
                  ...switch (widget.mode) {
                    2 => teams(),
                    _ => insights(rows),
                  },
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget heading(String title, String subtitle) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(subtitle, style: const TextStyle()),
      ],
    ),
  );

  Widget summary(String label, String value, String detail) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [AppTheme.navy, AppTheme.blue]),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white)),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 36,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(detail, style: const TextStyle(color: Colors.white)),
      ],
    ),
  );

  List<Widget> teams() {
    final active = departments.fold<int>(
      0,
      (sum, team) => sum + ((team['active_count'] as num?)?.toInt() ?? 0),
    );
    return [
      heading(
        'Assignment directory',
        'Recorded assignments, not staff availability.',
      ),
      summary(
        'Open assignments',
        '$active',
        '${departments.length} configured departments',
      ),
      if (departments.isEmpty) const Text('No departments configured.'),
      for (final team in departments)
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.business_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        team['name'].toString(),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: Text("${team['active_count'] ?? 0} open")),
                    Text("${team['overdue_count'] ?? 0} overdue"),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Widget breakdown(String title, Map<String, int> counts) {
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Section(
      title,
      Column(
        children: [
          if (entries.isEmpty) const Text('No data in this period.'),
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(entry.key)),
                      Text('${entry.value}'),
                    ],
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: total == 0 ? 0.0 : entry.value / total,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Map<String, int> countBy(List<Report> rows, String Function(Report) key) {
    final counts = <String, int>{};
    for (final report in rows) {
      counts.update(key(report), (n) => n + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  Widget submissionTrend(List<Report> rows) {
    final now = campusNow();
    final start = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: period - 1));
    final bucketDays = period == 7 ? 1 : 7;
    final counts = List<int>.filled((period / bucketDays).ceil(), 0);
    for (final report in rows) {
      final created = DateTime.tryParse(report.data['created_at'].toString());
      if (created == null) continue;
      final local = created.toUtc().add(const Duration(hours: 8));
      final day = DateTime.utc(local.year, local.month, local.day);
      final offset = day.difference(start).inDays;
      if (offset >= 0 && offset < period) counts[offset ~/ bucketDays]++;
    }
    final peak = counts.fold<int>(1, (a, b) => a > b ? a : b);
    return Section(
      'Submission trend',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            bucketDays == 1
                ? 'Daily report volume'
                : 'Report volume per 7-day interval',
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 112,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < counts.length; i++)
                  Expanded(
                    child: Tooltip(
                      message:
                          '${dateOnly(start.add(Duration(days: i * bucketDays)))}: ${counts[i]} reports',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${counts[i]}',
                              style: const TextStyle(fontSize: 10),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: 4 + 78 * counts[i] / peak,
                              decoration: BoxDecoration(
                                color: counts[i] == 0
                                    ? Theme.of(context)
                                          .colorScheme
                                          .outlineVariant
                                    : Theme.of(context).colorScheme.primary,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [Text(dateOnly(start)), Text(dateOnly(now))],
          ),
        ],
      ),
    );
  }

  Widget departmentPerformance(List<Report> rows) {
    final groups = <String, List<Report>>{};
    for (final report in rows) {
      groups.putIfAbsent(report.team ?? 'Unassigned', () => []).add(report);
    }
    final names = groups.keys.toList()..sort();
    return Section(
      'Department performance',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Based on current assignment of reports in the selected period.',
          ),
          if (names.isEmpty) const Text('No reports in this period.'),
          for (final name in names)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(name),
              subtitle: Text(
                '${groups[name]!.where((r) => r.overdue).length} overdue · '
                '${groups[name]!.length} total',
              ),
              trailing: Text(
                '${groups[name]!.where((r) => r.status == 'Resolved').length}'
                '/${groups[name]!.length} resolved',
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> insights(List<Report> rows) {
    final resolved = rows.where((r) => r.status == 'Resolved').length;
    final rate = rows.isEmpty ? 0 : (resolved * 100 / rows.length).round();
    final completed = rows.where((r) => r.status == 'Resolved');
    final durations = completed
        .map((r) => r.resolutionMinutes)
        .whereType<int>()
        .toList();
    durations.sort();
    final middle = durations.length ~/ 2;
    final median = durations.isEmpty
        ? '—'
        : formatDuration(
            durations.length.isOdd
                ? durations[middle]
                : ((durations[middle - 1] + durations[middle]) / 2).round(),
          );
    final dated = completed.where((r) => r.completedOnTime != null).toList();
    final onTime = dated.where((r) => r.completedOnTime == true).length;
    final average = durations.isEmpty
        ? '—'
        : formatDuration(
            (durations.reduce((a, b) => a + b) / durations.length).round(),
          );
    return [
      heading(
        'Service performance',
        'Reports submitted within the selected period.',
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final days in [7, 30, 90])
            ChoiceChip(
              label: Text('$days days'),
              selected: period == days,
              onSelected: (_) {
                setState(() {
                  period = days;
                  reports = null;
                });
                refreshVisibleData();
              },
            ),
        ],
      ),
      const SizedBox(height: 16),
      summary(
        'Resolution rate',
        rows.isEmpty ? '—' : '$rate%',
        '$resolved of ${rows.length} reports resolved',
      ),
      Section(
        'Completion performance',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Average resolution: $average'),
            const SizedBox(height: 6),
            Text('Median resolution: $median'),
            const SizedBox(height: 8),
            Text(
              dated.isEmpty
                  ? 'On-time completion: —'
                  : 'On-time completion: ${(onTime * 100 / dated.length).round()}% ($onTime of ${dated.length} dated completions)',
            ),
            const Text('Based on resolved reports submitted in this period.'),
          ],
        ),
      ),
      breakdown('Current status', countBy(rows, (r) => r.status)),
      const SizedBox(height: 12),
      breakdown('Report categories', countBy(rows, (r) => r.category)),
      const SizedBox(height: 12),
      breakdown('Campus locations', countBy(rows, (r) => r.location)),
      const SizedBox(height: 12),
      departmentPerformance(rows),
      const SizedBox(height: 12),
      submissionTrend(rows),
    ];
  }
}
