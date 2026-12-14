import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_service.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_widgets.dart';
import 'admin_decision_center.dart';
import 'report_details.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({
    super.key,
    required this.service,
    required this.profile,
    required this.onOpenReports,
    this.active = true,
  });

  final AdminService service;
  final Data profile;
  final ValueChanged<String> onOpenReports;
  final bool active;

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard>
    with VisibleRefresh<AdminDashboard> {
  late Future<List<dynamic>> dashboard;
  bool stale = false;
  DateTime? lastSync;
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
      if (mounted && identical(dashboard, previous)) {
        setState(() {
          dashboard = Future.value(result);
          stale = false;
          lastSync = campusNow();
        });
      }
    } catch (_) {
      if (background && mounted) setState(() => stale = true);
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
          tooltip: 'Decision centre',
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => AdminDecisionCenter(service: service),
            ),
          ),
          icon: const Icon(Icons.insights_outlined),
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
          final activity = snapshot.data![1] as List<Data>;
          final active = snapshot.data![2] as List<Report>;
          final pending = snapshot.data![3] as List<Report>;
          final urgent = snapshot.data![4] as List<Report>;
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
                if (stale) StaleDataNotice(refresh),
                if (lastSync != null)
                  Text(
                    'Updated ${lastSync!.toIso8601String().substring(11, 16)} MYT',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                Text(
                  MaterialLocalizations.of(context).formatFullDate(campusNow()),
                  style: theme.labelLarge?.copyWith(color: AppTheme.muted),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.navy, AppTheme.blue],
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MAINTENANCE COMMAND CENTRE',
                        style: theme.labelMedium?.copyWith(
                          color: Colors.white70,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Welcome, ${widget.profile['full_name']}',
                        style: theme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${(stats['pending'] as num).toInt() + (stats['in_progress'] as num).toInt()} reports awaiting completion',
                        style: theme.bodyLarge?.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 12),
                      LinearProgressIndicator(
                        value: (stats['total'] as num) == 0
                            ? 0
                            : ((stats['resolved'] as num) /
                                      (stats['total'] as num))
                                  .clamp(0.0, 1.0)
                                  .toDouble(),
                        color: Colors.white,
                        backgroundColor: Colors.white24,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${stats['resolved']} of ${stats['total']} reports resolved',
                        style: theme.labelMedium?.copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.insights_outlined),
                    title: const Text('Maintenance decision centre'),
                    subtitle: const Text(
                      'Smart triage, department suggestions and GPS hotspots',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => AdminDecisionCenter(service: service),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _AttentionSummary(stats),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => widget.onOpenReports('Pending'),
                      icon: const Icon(Icons.assignment_outlined),
                      label: const Text('Assign pending'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => widget.onOpenReports('In Progress'),
                      icon: const Icon(Icons.build_outlined),
                      label: const Text('Review ongoing'),
                    ),
                  ],
                ),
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
                Text('Needs attention', style: theme.titleLarge),
                const SizedBox(height: 10),
                if (attention.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No urgent, overdue, upcoming or pending reports.',
                    ),
                  )
                else
                  for (final report in attention.take(3))
                    ReportCard(report, () => openReport(report)),
                const SizedBox(height: 16),
                Section(
                  'Recent activity',
                  ActivityList(activity.take(8).toList()),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _AttentionSummary extends StatelessWidget {
  const _AttentionSummary(this.stats);

  final Data stats;

  @override
  Widget build(BuildContext context) {
    final overdue = (stats['overdue'] as num).toInt();
    final urgent = (stats['urgent'] as num).toInt();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.navy, Color(0xFF2456CC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CAMPUS MAINTENANCE',
            style: TextStyle(
              color: Color(0xFFCAD9FF),
              fontSize: 11,
              letterSpacing: 1.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Priority watch',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _count(overdue, 'Overdue', Icons.event_busy_outlined),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _count(urgent, 'Urgent', Icons.priority_high_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Review urgent issues and missed deadlines.',
            style: TextStyle(color: Color(0xFFDFE8FF), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _count(int count, String label, IconData icon) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: const Color(0xFFDFE8FF), size: 20),
        const SizedBox(height: 6),
        Text(
          '$count',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(label, style: const TextStyle(color: Colors.white)),
      ],
    ),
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
      key: ValueKey('dashboard-kpi-$label'),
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
