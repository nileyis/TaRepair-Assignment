import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_service.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_widgets.dart';
import 'report_details.dart';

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
  String taskFilter = 'All';
  String? teamFilter;
  int period = 30;

  @override
  Stream<void> get reportChanges => widget.service.reportChanges;

  @override
  void initState() {
    super.initState();
    reports = load();
  }

  Future<List<Report>> load() async {
    if (widget.mode == 3) departments = await widget.service.teams();
    final rows = <Report>[];
    final ids = <String>{};
    final filter = ReportFilter(
      status: widget.mode == 2 ? 'In Progress' : 'All',
      sort: widget.mode == 2 ? 'Deadline' : 'Newest',
      from: widget.mode == 4
          ? campusNow().subtract(Duration(days: period - 1))
          : null,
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

  Future<void> openReport(Report report) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ReportDetails(
          service: widget.service,
          reportId: report.id,
        ),
      ),
    );
    if (mounted) await refreshVisibleData();
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.mode) {
      2 => 'Task centre',
      3 => 'Maintenance teams',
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
                  2 => tasks(rows),
                  3 => teams(rows),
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

  List<Widget> tasks(List<Report> rows) {
    final overdue = rows.where((r) => r.overdue).length;
    final due = rows.where((r) => r.dueSoon).length;
    final filtered = rows.where(
      (r) => switch (taskFilter) {
        'Overdue' => r.overdue,
        'Due soon' => r.dueSoon,
        'Urgent' => r.priority == 'Urgent',
        _ => true,
      },
    );
    return [
      heading('Work orders', 'Track assigned jobs and upcoming deadlines.'),
      summary('Active assignments', '${rows.length}', '$overdue overdue · $due due soon'),
      Wrap(
        spacing: 8,
        children: [
          for (final label in ['All', 'Overdue', 'Due soon', 'Urgent'])
            ChoiceChip(
              label: Text(label),
              selected: taskFilter == label,
              onSelected: (_) => setState(() => taskFilter = label),
            ),
        ],
      ),
      const SizedBox(height: 16),
      if (filtered.isEmpty) const Text('No tasks match this filter.'),
      for (final report in filtered)
        ReportCard(report, () => openReport(report)),
    ];
  }

  List<Widget> teams(List<Report> rows) {
    final names = <String>{
      for (final team in departments) team['name'].toString(),
      for (final report in rows)
        if (report.team != null) report.team!,
    };
    final active = rows.where((r) => r.status == 'In Progress');
    return [
      heading('Team workload', 'Review department workload and assigned jobs.'),
      summary('Assigned active jobs', '${active.length}', '${names.length} departments'),
      for (final name in names)
        Card(
          child: ExpansionTile(
            key: PageStorageKey(name),
            initiallyExpanded: teamFilter == name,
            onExpansionChanged: (open) {
              teamFilter = open ? name : null;
            },
            leading: const Icon(Icons.groups_outlined),
            title: Text(name),
            subtitle: Text(
              '${active.where((r) => r.team == name).length} active · '
              '${rows.where((r) => r.team == name && r.status == 'Resolved').length} resolved',
            ),
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    if (!active.any((r) => r.team == name))
                      const Text('No active assignments.'),
                    for (final report in active.where((r) => r.team == name))
                      ReportCard(report, () => openReport(report)),
                  ],
                ),
              ),
            ],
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

  Future<void> export(List<Report> rows) async {
    final counts = countBy(rows, (r) => r.category);
    final csv = [
      'Category,Reports',
      for (final entry in counts.entries)
        '"${entry.key.replaceAll('"', '""')}",${entry.value}',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: csv));
    if (mounted) feedback(context, 'Category summary copied as CSV.');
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
      summary('Resolution rate', '$rate%', '$resolved of ${rows.length} reports resolved'),
      breakdown('Current status', countBy(rows, (r) => r.status)),
      const SizedBox(height: 12),
      breakdown('Report categories', countBy(rows, (r) => r.category)),
      const SizedBox(height: 12),
      breakdown('Campus locations', countBy(rows, (r) => r.location)),
      const SizedBox(height: 12),
      breakdown(
        'Daily submissions',
        countBy(rows, (r) => displayDate(r.data['created_at']).split(' · ').first),
      ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: () => export(rows),
        icon: const Icon(Icons.copy_rounded),
        label: const Text('Copy category summary (CSV)'),
      ),
    ];
  }
}
