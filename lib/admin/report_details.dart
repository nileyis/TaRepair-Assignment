import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_service.dart';
import '../widgets/admin_widgets.dart';
import 'assign_maintenance.dart';
import 'update_status.dart';

class ReportDetails extends StatefulWidget {
  final AdminService service;
  final String reportId;
  const ReportDetails({
    super.key,
    required this.service,
    required this.reportId,
  });
  @override
  State<ReportDetails> createState() => _ReportDetailsState();
}

class _ReportDetailsState extends State<ReportDetails>
    with VisibleRefresh<ReportDetails> {
  late Future<List<dynamic>> data;
  bool stale = false;
  DateTime? lastSync;
  AdminService get service => widget.service;
  @override
  void initState() {
    super.initState();
    data = load();
  }

  Future<List<dynamic>> load() => Future.wait([
    service.report(widget.reportId),
    service.activity(reportId: widget.reportId),
    service.linkedReports(widget.reportId),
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
      if (mounted && identical(data, previous)) {
        setState(() {
          data = Future.value(result);
          stale = false;
          lastSync = campusNow();
        });
      }
    } catch (_) {
      if (background && mounted) setState(() => stale = true);
    }
  }

  Widget line(String label, Object? value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12)),
        Text(value?.toString() ?? 'Not provided'),
      ],
    ),
  );
  Future<List<Report>> related(Report current) async {
    final matches = await service.reports(
      ReportFilter(
        category: current.category,
        from: campusNow().subtract(const Duration(days: 89)),
      ),
      pages: 10,
    );
    String normalize(String value) =>
        value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return matches
        .where(
          (r) =>
              r.id != current.id &&
              normalize(r.location) == normalize(current.location),
        )
        .take(12)
        .toList();
  }

  Future<void> compareRelated(Report current) async {
    final matches = related(current);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.72,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FutureBuilder<List<Report>>(
              future: matches,
              builder: (context, state) {
                if (state.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state.hasError)
                  return const Center(
                    child: Text('Unable to load related reports.'),
                  );
                final rows = state.data ?? [];
                return ListView(
                  children: [
                    Text(
                      'Possible recurring or duplicate issues',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Same normalized location and category in up to 200 recent reports over 90 days. Review the evidence; no records are merged automatically.',
                    ),
                    const SizedBox(height: 12),
                    Text('Selected: ${current.reference} · ${current.title}'),
                    Text(
                      '${current.status} · ${displayDate(current.data['created_at'])}',
                    ),
                    if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'No matching reports found in this sample.',
                        ),
                      ),
                    for (final match in rows)
                      Card(
                        child: ListTile(
                          title: Text('${match.reference} · ${match.title}'),
                          subtitle: Text(
                            '${match.status} · ${displayDate(match.data['created_at'])}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            Navigator.of(this.context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => ReportDetails(
                                  service: service,
                                  reportId: match.id,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> edit(Report r, bool assign, {List<Report> linked = const []}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => assign
            ? AssignMaintenance(service: service, report: r)
            : UpdateStatus(service: service, report: r, linked: linked),
      ),
    );
    if (mounted) await refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Report details'),
      actions: [
        IconButton(onPressed: refresh, icon: const Icon(Icons.refresh)),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<List<dynamic>>(
        future: data,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done && !s.hasData)
            return const Center(child: CircularProgressIndicator());
          if (s.hasError || !s.hasData) return ErrorState(refresh);
          final r = s.data![0] as Report;
          final a = s.data![1] as List<Data>;
          final linked = s.data![2] as List<Report>;
          final activeLinked = linked
              .where((item) => item.status == 'In Progress')
              .toList();
          final groupCurrent = linked.isEmpty ||
              activeLinked.any((item) => item.id == r.id && item.version == r.version);
          final d = r.data;
          final daysUntilDeadline = r.daysUntilDeadline;
          return Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (stale) StaleDataNotice(refresh),
                      if (lastSync != null)
                        Text(
                          'Updated ${lastSync!.toIso8601String().substring(11, 16)} MYT',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      Section(
                        r.reference,
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.title,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                StatusBadge(r.status),
                                if (r.priority != null)
                                  StatusBadge(r.priority!),
                                if (r.overdue) const StatusBadge('Overdue'),
                              ],
                            ),
                          ],
                        ),
                      ),
                      ReportProgress(r.status),
                      if (linked.isNotEmpty)
                        Section(
                          'Linked maintenance group',
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${linked.length} confirmed same-issue reports · ${activeLinked.length} active'),
                              const Text('Group progress and completion updates apply to all active linked reports. Each student keeps their original report.'),
                              if (!groupCurrent && r.status == 'In Progress')
                                const Text('Group changed while loading. Refresh before updating.'),
                              for (final item in linked)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(item.reference),
                                  subtitle: Text('${item.title} · ${item.status}'),
                                ),
                            ],
                          ),
                        ),
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.compare_arrows),
                          title: const Text('Compare related reports'),
                          subtitle: const Text(
                            'Check repeated issues at this location',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => compareRelated(r),
                        ),
                      ),
                      Card(
                        child: ExpansionTile(
                          title: const Text('Reporter information'),
                          childrenPadding: const EdgeInsets.all(16),
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                line('Name', d['reporter_name']),
                                line('Student ID', d['student_id']),
                                line('Faculty', d['faculty']),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Section(
                        'Issue information',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            line('Location', r.location),
                            line('Category', r.category),
                            line('Description', d['description']),

                            const SizedBox(height: 8),
                            if (d['image_path'] != null &&
                                !(r.status == 'Resolved' &&
                                    d['completion_image_path'] != null))
                              EvidenceImage(service, d['image_path'] as String)
                            else if (d['image_path'] == null)
                              const Text('No original evidence attached.'),
                          ],
                        ),
                      ),
                      if (r.team != null)
                        Section(
                          'Maintenance assignment',
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              line('Department', r.team),
                              line('Assigned by', d['assigned_by_name']),

                              line('Target date', r.deadline),
                              line('Remarks', d['assignment_remarks']),
                              if (daysUntilDeadline != null)
                                Text(switch (daysUntilDeadline) {
                                  < -1 => '${-daysUntilDeadline} days overdue',
                                  -1 => '1 day overdue',
                                  0 => 'Due today',
                                  1 => '1 day remaining',
                                  _ => '$daysUntilDeadline days remaining',
                                }),
                            ],
                          ),
                        ),
                      if (r.status == 'Resolved')
                        Section(
                          'Resolution summary',
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              line(
                                'Completion remarks',
                                d['completion_remarks'],
                              ),
                              line('Resolved by', d['resolved_by_name']),

                              if (d['resolved_at'] != null)
                                line(
                                  'Resolution duration',
                                  r.resolutionMinutes == null
                                      ? 'Not available'
                                      : formatDuration(r.resolutionMinutes!),
                                ),
                              if (d['completion_image_path'] != null &&
                                  d['image_path'] == null)
                                EvidenceImage(
                                  service,
                                  d['completion_image_path'] as String,
                                )
                              else if (d['completion_image_path'] == null)
                                const Text('No completion image attached.'),
                            ],
                          ),
                        ),
                      if (r.status == 'Resolved' &&
                          d['image_path'] is String &&
                          d['completion_image_path'] is String)
                        Section(
                          'Before and after',
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  children: [
                                    const Text('Before'),
                                    EvidenceImage(
                                      service,
                                      d['image_path'] as String,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  children: [
                                    const Text('After'),
                                    EvidenceImage(
                                      service,
                                      d['completion_image_path'] as String,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      Section('Activity timeline', ActivityList(a)),
                    ],
                  ),
                ),
              ),
              ActionFooter(
                children: [
                  if (r.status == 'Pending')
                    FilledButton.icon(
                      onPressed: () => edit(r, true),
                      icon: const Icon(Icons.assignment_ind_outlined),
                      label: const Text('Assign maintenance'),
                    ),
                  if (r.status == 'In Progress') ...[
                    if (linked.isEmpty)
                    OutlinedButton.icon(
                      onPressed: () => edit(r, true),
                      icon: const Icon(Icons.edit),
                      label: const Text('Edit assignment'),
                    ),
                    FilledButton.icon(
                      onPressed: stale || !groupCurrent
                          ? null
                          : () => edit(r, false, linked: activeLinked),
                      icon: const Icon(Icons.update),
                      label: Text(linked.isEmpty ? 'Update status' : 'Update linked group (${activeLinked.length})'),
                    ),
                  ],
                  if (r.status == 'Resolved')
                    const Center(child: Text('Resolved · Read-only history')),
                ],
              ),
            ],
          );
        },
      ),
    ),
  );
}
