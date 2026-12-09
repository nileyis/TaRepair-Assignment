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
        Text(
          label,
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
        ),
        Text(value?.toString() ?? 'Not provided'),
      ],
    ),
  );
  Future<void> edit(Report r, bool assign) async {
    await Navigator.push(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => assign
            ? AssignMaintenance(service: service, report: r)
            : UpdateStatus(service: service, report: r),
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
                    OutlinedButton.icon(
                      onPressed: () => edit(r, true),
                      icon: const Icon(Icons.edit),
                      label: const Text('Edit assignment'),
                    ),
                    FilledButton.icon(
                      onPressed: () => edit(r, false),
                      icon: const Icon(Icons.update),
                      label: const Text('Update status'),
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
