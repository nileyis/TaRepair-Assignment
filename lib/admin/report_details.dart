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
      if (background && mounted && identical(data, previous)) {
        setState(() {
          data = Future.value(result);
        });
      }
    } catch (_) {
      // Background failures keep the last successful snapshot visible.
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
          return RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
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
                          if (r.priority != null) StatusBadge(r.priority!),
                          if (r.overdue) const StatusBadge('Overdue'),
                        ],
                      ),
                    ],
                  ),
                ),
                Section(
                  'Report progress',
                  Column(
                    children: [
                      for (var i = 0; i < statuses.length; i++)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            i <= statuses.indexOf(r.status)
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: i <= statuses.indexOf(r.status)
                                ? const Color(0xFF1565C0)
                                : Colors.grey,
                          ),
                          title: Text(statuses[i]),
                          subtitle: i <= statuses.indexOf(r.status)
                              ? Text(
                                  displayDate(
                                    d[[
                                      'created_at',
                                      'assigned_at',
                                      'resolved_at',
                                    ][i]],
                                  ),
                                )
                              : null,
                        ),
                    ],
                  ),
                ),
                Section(
                  'Reporter',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      line('Name', d['reporter_name']),
                      line('Student ID', d['student_id']),
                      line('Faculty', d['faculty']),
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
                      line('Submitted', displayDate(d['created_at'])),
                      const SizedBox(height: 8),
                      if (d['image_path'] != null)
                        EvidenceImage(service, d['image_path'] as String)
                      else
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
                        line('Team', r.team),
                        line('Assigned by', d['assigned_by_name']),
                        line('Priority', r.priority),
                        line('Assigned', displayDate(d['assigned_at'])),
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
                        line('Completion remarks', d['completion_remarks']),
                        line('Resolved by', d['resolved_by_name']),
                        line('Resolved at', displayDate(d['resolved_at'])),
                        if (d['resolved_at'] != null)
                          line(
                            'Resolution duration',
                            DateTime.parse(d['resolved_at'] as String)
                                    .difference(
                                      DateTime.parse(d['created_at'] as String),
                                    )
                                    .inHours
                                    .toString() +
                                ' hours',
                          ),
                        if (d['completion_image_path'] != null)
                          EvidenceImage(
                            service,
                            d['completion_image_path'] as String,
                          )
                        else
                          const Text('No completion image attached.'),
                      ],
                    ),
                  ),
                Section('Activity timeline', ActivityList(a)),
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
                    label: const Text('Edit or reassign maintenance'),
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
          );
        },
      ),
    ),
  );
}
