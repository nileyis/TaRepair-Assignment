import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../services/admin_service.dart';
import '../widgets/admin_widgets.dart';

class AssignMaintenance extends StatefulWidget {
  final AdminService service;
  final Report report;
  const AssignMaintenance({
    super.key,
    required this.service,
    required this.report,
  });
  @override
  State<AssignMaintenance> createState() => _AssignMaintenanceState();
}

class _AssignMaintenanceState extends State<AssignMaintenance> {
  final form = GlobalKey<FormState>();
  late final TextEditingController remarks, reason;
  late Future<List<Data>> teams;
  String? team;
  late String priority;
  DateTime? deadline;
  bool saving = false, dirty = false, allowExit = false;
  Report get r => widget.report;
  @override
  void initState() {
    super.initState();
    team = r.teamId;
    priority = r.priority ?? 'Medium';
    deadline = DateTime.tryParse(r.data['target_date']?.toString() ?? '');
    remarks = TextEditingController(
      text: r.data['assignment_remarks']?.toString() ?? '',
    );
    reason = TextEditingController();
    teams = widget.service.teams();
  }

  @override
  void dispose() {
    remarks.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> leave() async {
    if (saving) return;
    if (!dirty ||
        await confirmAction(
          context,
          'Discard changes?',
          'Unsaved assignment changes will be lost.',
        )) {
      if (mounted) {
        setState(() => allowExit = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      }
    }
  }

  Future<void> save(List<Data> list) async {
    if (saving ||
        !form.currentState!.validate() ||
        deadline == null ||
        team == null) {
      if (deadline == null || team == null)
        feedback(context, 'Select a department and target date.');
      return;
    }
    final name = list.firstWhere((t) => t['id'] == team)['name'].toString();
    if (!await confirmAction(
      context,
      'Confirm assignment',
      r.reference +
          '\nDepartment: ' +
          name +
          '\nPriority: ' +
          priority +
          '\nDue: ' +
          dateOnly(deadline!) +
          '\nRemarks: ' +
          remarks.text,
    ))
      return;
    if (!mounted) return;
    setState(() => saving = true);
    try {
      await widget.service.assign(
        r,
        team!,
        priority,
        deadline!,
        remarks.text.trim(),
        reason.text.trim(),
      );
      if (!mounted) return;
      feedback(context, 'Assignment saved.');
      setState(() => allowExit = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context, true);
      });
    } catch (e) {
      if (mounted) feedback(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: allowExit || (!dirty && !saving),
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) leave();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          r.status == 'Pending' ? 'Assign maintenance' : 'Edit assignment',
        ),
      ),
      body: SafeArea(
        child: FutureBuilder<List<Data>>(
          future: teams,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done)
              return const Center(child: CircularProgressIndicator());
            if (s.hasError || !s.hasData)
              return ErrorState(
                () => setState(() {
                  teams = widget.service.teams();
                }),
              );
            final list = s.data!;
            final recommendation = list
                .where((t) => t['name'] == r.category)
                .firstOrNull;
            final selected = list.any((t) => t['id'] == team) ? team : null;
            return Form(
              key: form,
              onChanged: () {
                if (!dirty) setState(() => dirty = true);
              },
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Section(
                          r.reference,
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.title,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              Text(r.location + ' · ' + r.category),
                              const SizedBox(height: 8),
                              StatusBadge(r.status),
                            ],
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Contact the selected department outside TARepair.',
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: ValueKey(selected),
                          initialValue: selected,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Maintenance department',
                            helperText: recommendation == null
                                ? null
                                : 'Suggested: ${recommendation['name']}',
                          ),
                          items: list
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t['id'] as String,
                                  child: Text(
                                    t['name'].toString(),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          validator: (v) => v == null
                              ? 'Select a maintenance department'
                              : null,
                          onChanged: saving
                              ? null
                              : (v) => setState(() => team = v),
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          initialValue: priority,
                          decoration: const InputDecoration(
                            labelText: 'Priority',
                          ),
                          items: priorities
                              .map(
                                (p) =>
                                    DropdownMenuItem(value: p, child: Text(p)),
                              )
                              .toList(),
                          onChanged: saving
                              ? null
                              : (v) => setState(() => priority = v!),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(switch (priority) {
                            'Low' => 'Routine, non-disruptive issue.',
                            'Medium' => 'Normal maintenance request.',
                            'High' =>
                              'Significant disruption; prioritize attention.',
                            _ => 'Urgent issue requiring prompt attention.',
                          }),
                        ),
                        OutlinedButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  final today = DateTime.parse(
                                    dateOnly(campusNow()),
                                  );
                                  final previous = deadline;
                                  final last = today.add(
                                    const Duration(days: 1825),
                                  );
                                  final initial =
                                      previous == null ||
                                          previous.isBefore(today)
                                      ? today
                                      : previous.isAfter(last)
                                      ? last
                                      : previous;
                                  final picked = await showDatePicker(
                                    useRootNavigator: false,
                                    context: context,
                                    initialDate: initial,
                                    firstDate: today,
                                    lastDate: last,
                                  );
                                  if (picked != null && mounted)
                                    setState(() {
                                      deadline = picked;
                                      dirty = true;
                                    });
                                },
                          icon: const Icon(Icons.calendar_month),
                          label: Text(
                            deadline == null
                                ? 'Select target completion date'
                                : dateOnly(deadline!),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: remarks,
                          enabled: !saving,
                          maxLines: 4,
                          maxLength: 1000,
                          decoration: const InputDecoration(
                            labelText: 'Assignment remarks',
                            alignLabelWithHint: true,
                            hintText:
                                'Record coordination details or instructions',
                          ),
                        ),
                        if (r.teamId != null &&
                            selected != null &&
                            selected != r.teamId)
                          TextFormField(
                            controller: reason,
                            enabled: !saving,
                            maxLines: 3,
                            maxLength: 1000,
                            decoration: const InputDecoration(
                              labelText: 'Reason for reassignment',
                            ),
                            validator: (v) => (v?.trim().length ?? 0) < 3
                                ? 'Enter a meaningful reason'
                                : null,
                          ),
                      ],
                    ),
                  ),
                  ActionFooter(
                    children: [
                      FilledButton(
                        onPressed: saving ? null : () => save(list),
                        child: Text(
                          saving
                              ? 'Saving...'
                              : r.status == 'Pending'
                              ? 'Assign maintenance'
                              : 'Save assignment',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}
