import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_service.dart';
import '../widgets/admin_widgets.dart';
import 'reports_list.dart';
import 'report_details.dart';

class AdminDashboard extends StatefulWidget {
  final AdminService service;
  final Data profile;
  const AdminDashboard({
    super.key,
    required this.service,
    required this.profile,
  });
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard>
    with VisibleRefresh<AdminDashboard> {
  late Future<List<dynamic>> data;
  AdminService get service => widget.service;
  @override
  void initState() {
    super.initState();
    data = load();
  }

  Future<List<dynamic>> load() => Future.wait([
    service.statistics(),
    service.teams(),
    service.reports(const ReportFilter()),
    service.activity(),
    service.reports(
      const ReportFilter(status: 'In Progress', sort: 'Deadline'),
    ),
    service.reports(const ReportFilter(status: 'Pending')),
    service.reports(const ReportFilter(urgent: true)),
  ]);
  @override
  Stream<void> get reportChanges => service.reportChanges;

  @override
  Future<void> refreshVisibleData() => refresh(background: true);

  Future<void> refresh({bool background = false}) async {
    final next = load();
    if (!background && mounted)
      setState(() {
        data = next;
      });
    final previous = data;
    try {
      final result = await next;
      if (background && mounted && identical(data, previous)) {
        setState(() {
          data = Future.value(result);
        });
      }
    } catch (_) {
      // Background failures keep the last successful snapshot visible.
    }
  }

  Future<void> openList([String status = 'All']) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ReportsList(service: service, initialStatus: status),
      ),
    );
    if (mounted) await refresh();
  }

  Future<void> openReport(Report r) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ReportDetails(service: service, reportId: r.id),
      ),
    );
    if (mounted) await refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('TARepair | Admin'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: refresh,
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: 'Sign out',
          onPressed: () async {
            if (await confirmAction(
              context,
              'Sign out?',
              'End the current administrator session.',
            ))
              await service.client.auth.signOut();
          },
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<List<dynamic>>(
        future: data,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done && !s.hasData)
            return const Center(child: CircularProgressIndicator());
          if (s.hasError || !s.hasData) return ErrorState(refresh);
          final stats = s.data![0] as Data;
          final teams = s.data![1] as List<Data>;
          final reports = s.data![2] as List<Report>;
          final activity = s.data![3] as List<Data>;
          final active = s.data![4] as List<Report>;
          final pending = s.data![5] as List<Report>;
          final urgent = s.data![6] as List<Report>;
          final attention = <String, Report>{
            for (final r in [
              ...urgent,
              ...active.where((r) => r.overdue || r.dueSoon),
              ...pending,
            ])
              r.id: r,
          }.values.take(6);
          final total = (stats['total'] as num).toInt();
          final resolved = (stats['resolved'] as num).toInt();
          final rate = total == 0 ? 0.0 : resolved / total;
          final counts = [
            stats['pending'] as num,
            stats['in_progress'] as num,
            stats['resolved'] as num,
          ];
          final chartColors = [
            const Color(0xFFE5A329),
            const Color(0xFF1565C0),
            const Color(0xFF25834A),
          ];
          return RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CAMPUS MAINTENANCE',
                        style: TextStyle(
                          color: Colors.white70,
                          letterSpacing: 1.6,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Welcome, ' + widget.profile['full_name'].toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        dateOnly(campusNow()),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text('Overview', style: Theme.of(context).textTheme.titleLarge),
                LayoutBuilder(
                  builder: (context, c) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in [
                        (
                          'All',
                          'Total reports',
                          total,
                          Icons.assignment_outlined,
                        ),
                        ('Pending', 'Pending', counts[0], Icons.schedule),
                        (
                          'In Progress',
                          'In progress',
                          counts[1],
                          Icons.build_outlined,
                        ),
                        (
                          'Resolved',
                          'Resolved',
                          resolved,
                          Icons.check_circle_outline,
                        ),
                      ])
                        SizedBox(
                          width: (c.maxWidth - 8) / 2,
                          child: Card(
                            color: Colors.white,
                            elevation: 0,
                            child: InkWell(
                              onTap: () => openList(item.$1),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      item.$4,
                                      color: const Color(0xFF1565C0),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      item.$3.toString(),
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    Text(item.$2),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Section(
                  'Resolution performance',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (rate * 100).toStringAsFixed(1) + '% resolved',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: rate,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      const SizedBox(height: 12),
                      Text('Active reports: ' + (total - resolved).toString()),
                      Text(
                        'Overdue assignments: ' + stats['overdue'].toString(),
                      ),
                      Text('Urgent assignments: ' + stats['urgent'].toString()),
                      Text(
                        'Average resolution: ' +
                            (stats['average_hours'] == null
                                ? 'Not available'
                                : (stats['average_hours'] as num)
                                          .toStringAsFixed(1) +
                                      ' hours'),
                      ),
                    ],
                  ),
                ),
                Section(
                  'Status distribution',
                  Column(
                    children: [
                      SizedBox(
                        height: 18,
                        child: total == 0
                            ? const LinearProgressIndicator(value: 0)
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: Row(
                                  children: [
                                    for (var i = 0; i < 3; i++)
                                      if (counts[i] > 0)
                                        Expanded(
                                          flex: counts[i].toInt(),
                                          child: ColoredBox(
                                            color: chartColors[i],
                                          ),
                                        ),
                                  ],
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < 3; i++)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: () => openList(statuses[i]),
                          leading: Icon(
                            Icons.circle,
                            color: chartColors[i],
                            size: 14,
                          ),
                          title: Text(statuses[i]),
                          trailing: Text(counts[i].toString()),
                        ),
                    ],
                  ),
                ),
                Section(
                  'Attention required',
                  Column(
                    children: [
                      if (attention.isEmpty)
                        const Text(
                          'No urgent, overdue, upcoming or pending reports.',
                        ),
                      for (final r in attention)
                        ReportCard(r, () => openReport(r)),
                    ],
                  ),
                ),
                Section(
                  'Maintenance team workload',
                  Column(
                    children: [
                      if (teams.isEmpty) const Text('No active teams.'),
                      for (final t in teams)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.groups_outlined),
                          title: Text(t['name'].toString()),
                          subtitle: Text(
                            t['overdue_count'].toString() + ' overdue',
                          ),
                          trailing: Text(
                            t['active_count'].toString() + ' active',
                          ),
                        ),
                    ],
                  ),
                ),
                Section(
                  'Recent reports',
                  Column(
                    children: [
                      if (reports.isEmpty)
                        const Text('No reports have been submitted.'),
                      for (final r in reports.take(5))
                        ReportCard(r, () => openReport(r)),
                      OutlinedButton(
                        onPressed: () => openList(),
                        child: const Text('View all reports'),
                      ),
                    ],
                  ),
                ),
                Section('Recent activity', ActivityList(activity)),
              ],
            ),
          );
        },
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: FilledButton.icon(
          onPressed: () => openList(),
          icon: const Icon(Icons.list_alt),
          label: const Text('Manage reports'),
        ),
      ),
    ),
  );
}
