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
  });

  final AdminService service;
  final int mode;

  @override
  State<OperationsView> createState() => _OperationsViewState();
}

class _OperationsViewState extends State<OperationsView>
    with VisibleRefresh<OperationsView> {
  late Future<List<Report>> reports;
  List<Data> departments = [];
  int period = 30;

  @override
  Stream<void> get reportChanges => widget.service.reportChanges;

  @override
  void initState() {
    super.initState();
    reports = load();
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
    final next = load();
    setState(() => reports = next);
    try {
      await next;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.mode) {
      2 => 'Maintenance teams',
      _ => 'Performance insights',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: refreshVisibleData,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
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
                children: switch (widget.mode) {
                  2 => teams(),
                  _ => insights(rows),
                },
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
        Text(subtitle, style: const TextStyle(color: AppTheme.muted)),
      ],
    ),
  );

  Widget summary(String label, String value, String detail) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [AppTheme.navy, AppTheme.blue],
      ),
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
      0, (sum, team) => sum + ((team['active_count'] as num?)?.toInt() ?? 0),
    );
    return [
      heading('Department directory', 'Assignment records only. Maintenance personnel do not use TARepair.'),
      summary('Open assignments', '$active', '${departments.length} configured departments'),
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
                    const Icon(Icons.business_outlined, color: AppTheme.blue),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(team['name'].toString(), style: Theme.of(context).textTheme.titleMedium),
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
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: active == 0 ? 0.0 : ((team['active_count'] as num?)?.toDouble() ?? 0) / active,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(8),
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 8),
      const Text(
        'Counts reflect administrator-recorded assignments, not staff availability or live job activity.',
        style: TextStyle(color: AppTheme.muted),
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

  List<Widget> insights(List<Report> rows) {
    final resolved = rows.where((r) => r.status == 'Resolved').length;
    final rate = rows.isEmpty ? 0 : (resolved * 100 / rows.length).round();
    return [
      heading('Service performance', 'Reports submitted within the selected period.'),
      Wrap(
        spacing: 8,
        children: [
          for (final days in [7, 30, 90])
            ChoiceChip(
              label: Text('$days days'),
              selected: period == days,
              onSelected: (_) {
                setState(() => period = days);
                refreshVisibleData();
              },
            ),
        ],
      ),
      const SizedBox(height: 16),
      summary('Resolution rate', rows.isEmpty ? '—' : '$rate%', '$resolved of ${rows.length} reports resolved'),
      breakdown('Current status', countBy(rows, (r) => r.status)),
      const SizedBox(height: 12),
      breakdown('Report categories', countBy(rows, (r) => r.category)),
      const SizedBox(height: 12),
      breakdown('Campus locations', countBy(rows, (r) => r.location)),
      const SizedBox(height: 12),
      breakdown(
        'Submission dates',
        countBy(rows, (r) => displayDate(r.data['created_at']).split(' · ').first),
      ),

    ];
  }
}
