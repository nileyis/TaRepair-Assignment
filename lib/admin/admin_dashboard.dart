import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_service.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_widgets.dart';
import 'report_details.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({
    super.key,
    required this.service,
    required this.profile,
    required this.onOpenReports,
    this.active = true,
    this.onOpenTab,
  });

  final AdminService service;
  final Data profile;
  final ValueChanged<String> onOpenReports;
  final bool active;
  final ValueChanged<int>? onOpenTab;

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard>
    with VisibleRefresh<AdminDashboard> {
  late Future<List<dynamic>> dashboard;
  AdminService get service => widget.service;

  @override
  void initState() {
    super.initState();
    dashboard = load();
  }

  @override
  void didUpdateWidget(covariant AdminDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) refreshVisibleData();
  }

  @override
  bool get refreshEnabled => widget.active;

  @override
  Stream<void> get reportChanges => service.reportChanges;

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
  Future<void> refreshVisibleData() => refresh(background: true);

  Future<void> refresh({bool background = false}) async {
    final next = load();
    if (!background) {
      setState(() {
        dashboard = next;
      });
    }
    final previous = dashboard;
    try {
      final result = await next;
      if (background && mounted && identical(dashboard, previous)) {
        setState(() {
          dashboard = Future.value(result);
        });
      }
    } catch (_) {
    }
  }

  Future<void> openReport(Report report) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ReportDetails(service: service, reportId: report.id),
      ),
    );
    if (mounted) await refresh();
  }

  Future<void> signOut() async {
    if (await confirmAction(context, 'Sign out?', 'End your admin session.')) {
      await service.client.auth.signOut();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppTheme.navy,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.build_outlined,
              color: Colors.white,
              size: 17,
            ),
          ),
          const SizedBox(width: 10),
          const Text('TARepair'),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh overview',
          onPressed: refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
        IconButton(
          tooltip: 'Sign out',
          onPressed: signOut,
          icon: const Icon(Icons.logout_rounded),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: FutureBuilder<List<dynamic>>(
        future: dashboard,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData)
            return ErrorState(refresh);

          final stats = snapshot.data![0] as Data;
          final teams = snapshot.data![1] as List<Data>;
          final recent = snapshot.data![2] as List<Report>;
          final activity = snapshot.data![3] as List<Data>;
          final active = snapshot.data![4] as List<Report>;
          final pending = snapshot.data![5] as List<Report>;
          final urgent = snapshot.data![6] as List<Report>;
          final attention = <String, Report>{
            for (final report in [
              ...urgent,
              ...active.where((report) => report.overdue || report.dueSoon),
              ...pending,
            ])
              report.id: report,
          }.values;
          final metrics = [
            (
              'All',
              'Total reports',
              (stats['total'] as num).toInt(),
              Icons.assignment_outlined,
              AppTheme.navy,
            ),
            (
              'Pending',
              'Pending',
              (stats['pending'] as num).toInt(),
              Icons.schedule_rounded,
              const Color(0xFF865008),
            ),
            (
              'In Progress',
              'In progress',
              (stats['in_progress'] as num).toInt(),
              Icons.build_outlined,
              AppTheme.blue,
            ),
            (
              'Resolved',
              'Resolved',
              (stats['resolved'] as num).toInt(),
              Icons.check_circle_outline_rounded,
              const Color(0xFF176C53),
            ),
          ];
          final theme = Theme.of(context).textTheme;
          return RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              primary: false,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              children: [
                Text(
                  MaterialLocalizations.of(context).formatFullDate(campusNow()),
                  style: theme.labelLarge?.copyWith(color: AppTheme.muted),
                ),
                const SizedBox(height: 4),
                Text('Operations centre', style: theme.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  'Welcome, ${widget.profile['full_name']}',
                  style: theme.bodyMedium?.copyWith(color: AppTheme.muted),
                ),
                const SizedBox(height: 16),
                if (widget.onOpenTab != null)
                  Row(
                    children: [
                      for (final (index, label, icon) in [
                        (2, 'Tasks', Icons.checklist_rounded),
                        (3, 'Teams', Icons.groups_outlined),
                        (4, 'Insights', Icons.bar_chart_rounded),
                      ])
                        Expanded(
                          child: TextButton(
                            onPressed: () => widget.onOpenTab!(index),
                            child: Column(
                              children: [Icon(icon), Text(label)],
                            ),
                          ),
                        ),
                    ],
                  ),
                _ResolutionSummary(stats),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 680 ? 4 : 2;
                    const gap = 10.0;
                    final width =
                        (constraints.maxWidth - (columns - 1) * gap) / columns;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final (status, label, count, icon, color)
                            in metrics)
                          SizedBox(
                            width: width,
                            child: _MetricTile(
                              label: label,
                              count: count,
                              icon: icon,
                              color: color,
                              onTap: () => widget.onOpenReports(status),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: Text('Needs attention', style: theme.titleLarge),
                    ),
                    TextButton(
                      onPressed: () => widget.onOpenReports('All'),
                      child: const Text('View all reports'),
                    ),
                  ],
                ),
                if (attention.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No urgent, overdue, upcoming or pending reports.',
                    ),
                  )
                else
                  for (final report in attention.take(6))
                    ReportCard(report, () => openReport(report)),
                const SizedBox(height: 16),
                Section(
                  'Maintenance team workload',
                  Column(
                    children: [
                      if (teams.isEmpty) const Text('No active teams.'),
                      for (final team in teams)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.groups_outlined),
                          title: Text(team['name'].toString()),
                          subtitle: Text(
                            '${team['overdue_count'] ?? 0} overdue',
                          ),
                          trailing: Text('${team['active_count']} active'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Section(
                  'Recent reports',
                  Column(
                    children: [
                      if (recent.isEmpty)
                        const Text('No reports have been submitted.'),
                      for (final report in recent.take(5))
                        ReportCard(report, () => openReport(report)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Section('Recent activity', ActivityList(activity)),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _ResolutionSummary extends StatelessWidget {
  const _ResolutionSummary(this.stats);

  final Data stats;

  @override
  Widget build(BuildContext context) {
    final total = (stats['total'] as num).toInt();
    final resolved = (stats['resolved'] as num).toInt();
    final pending = (stats['pending'] as num).toInt();
    final active = (stats['in_progress'] as num).toInt();
    final average = stats['average_hours'] as num?;
    final ratio = total == 0 ? 0 : resolved * 100 / total;
    final typography = Theme.of(context).textTheme;
    const muted = Color(0xFFB8CAEE);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.navy, Color(0xFF244AA0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Resolution rate',
              style: typography.labelLarge?.copyWith(color: muted),
            ),
            const SizedBox(height: 4),
            Text(
              '${ratio.toStringAsFixed(0)}%',
              style: typography.headlineLarge?.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 2),
            Text(
              '$resolved of $total reports resolved',
              style: typography.bodyMedium?.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                height: 8,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (total == 0)
                      const Expanded(
                        child: ColoredBox(color: Color(0xFF4664A3)),
                      ),
                    if (pending > 0)
                      Expanded(
                        flex: pending,
                        child: const ColoredBox(color: Color(0xFFFFC475)),
                      ),
                    if (active > 0)
                      Expanded(
                        flex: active,
                        child: const ColoredBox(color: Color(0xFF83AEFF)),
                      ),
                    if (resolved > 0)
                      Expanded(
                        flex: resolved,
                        child: const ColoredBox(color: Color(0xFF6CE0B9)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 5,
              children: [
                _legend('Pending', const Color(0xFFFFC475)),
                _legend('In progress', const Color(0xFF83AEFF)),
                _legend('Resolved', const Color(0xFF6CE0B9)),
              ],
            ),
            const Divider(height: 24, color: Color(0xFF5270A8)),
            Wrap(
              spacing: 16,
              runSpacing: 7,
              children: [
                Text(
                  '${stats['overdue']} overdue',
                  style: const TextStyle(color: Color(0xFFFFC475)),
                ),
                Text(
                  '${stats['urgent']} urgent',
                  style: const TextStyle(color: Colors.white),
                ),
                if (average != null)
                  Text(
                    '${average.toStringAsFixed(1)}h avg. to resolve',
                    style: const TextStyle(color: muted),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _legend(String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 8, color: color),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 12, color: Colors.white)),
    ],
  );
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.count,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: color),
                const Spacer(),
                const Icon(
                  Icons.arrow_outward_rounded,
                  size: 15,
                  color: AppTheme.muted,
                ),
              ],
            ),
            const SizedBox(height: 7),
            Text('$count', style: Theme.of(context).textTheme.headlineSmall),
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    ),
  );
}
