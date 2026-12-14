import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../services/admin_decision_rules.dart';
import '../services/admin_decision_service.dart';
import '../services/admin_local_store.dart';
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
  final overrideReason = TextEditingController();
  TriageResult? currentAssessment;
  late Future<List<Data>> teams;
  late Future<TriageResult?> assessment;
  bool draftBusy = false;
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
    assessment = loadAssessment();
  }

  @override
  void dispose() {
    remarks.dispose();
    reason.dispose();
    overrideReason.dispose();
    super.dispose();
  }

  Future<TriageResult?> loadAssessment() async {
    if (widget.service.currentAccountId == null) return null;
    try {
      final result = await AdminDecisionService(widget.service).assess(r);
      currentAssessment = result;
      return result;
    } catch (_) {
      currentAssessment = null;
      return null;
    }
  }

  Future<void> saveDraft() async {
    final account = widget.service.currentAccountId;
    if (account == null || draftBusy || saving) return;
    setState(() => draftBusy = true);
    try {
      await AdminLocalStore.instance.saveAssignment(
        account: account,
        report: r,
        team: team,
        priority: priority,
        deadline: deadline,
      );
      if (widget.service.currentAccountId != account) {
        await AdminLocalStore.instance.clear(account);
        return;
      }
      if (mounted) {
        feedback(context, 'Assignment selections saved on this device.');
      }
    } catch (_) {
      if (mounted) feedback(context, 'Unable to save a local draft.');
    } finally {
      if (mounted) setState(() => draftBusy = false);
    }
  }

  Future<void> restoreDraft(List<Data> list) async {
    final account = widget.service.currentAccountId;
    if (account == null || draftBusy || saving) return;
    setState(() => draftBusy = true);
    try {
      final draft = await AdminLocalStore.instance.assignment(account, r);
      if (!mounted || widget.service.currentAccountId != account) {
        return;
      }
      if (draft == null) {
        feedback(context, 'No current draft. Outdated drafts expire.');
        return;
      }
      final candidate = draft['team'] as String?;
      final value = draft['priority'] as String;
      final date = DateTime.tryParse('${draft['deadline']}');
      final today = DateTime.parse(dateOnly(campusNow()));
      setState(() {
        team = list.any((t) => t['id'] == candidate) ? candidate : null;
        priority = priorities.contains(value) ? value : 'Medium';
        deadline = date != null && !date.isBefore(today) ? date : null;
        dirty = true;
      });
      feedback(context, 'Draft restored. Review before submitting online.');
    } catch (_) {
      if (mounted) feedback(context, 'Unable to restore the local draft.');
    } finally {
      if (mounted) setState(() => draftBusy = false);
    }
  }

  Future<void> leave() async {
    if (saving || draftBusy) return;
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

  bool requiresOverride(List<Data> list) {
    final suggestion = currentAssessment;
    final recommendedTeam = recommendDepartment(r.category, list);
    final suggestedDeadline = suggestion == null
        ? null
        : DateTime.parse(dateOnly(campusNow()))
              .add(Duration(days: targetDays(suggestion.priority)));
    return (suggestion != null && priority != suggestion.priority) ||
        (recommendedTeam != null && team != recommendedTeam['id']) ||
        (suggestedDeadline != null &&
            deadline != null &&
            dateOnly(deadline!) != dateOnly(suggestedDeadline));
  }

  Future<void> save(List<Data> list) async {
    if (saving ||
        draftBusy ||
        !form.currentState!.validate() ||
        deadline == null ||
        team == null) {
      if (deadline == null || team == null)
        feedback(context, 'Select a department and target date.');
      return;
    }
    final today = DateTime.parse(dateOnly(campusNow()));
    if (deadline!.isBefore(today) || !list.any((t) => t['id'] == team)) {
      feedback(context, 'Select a current department and a non-expired date.');
      return;
    }
    final overridden = requiresOverride(list);
    final justification = overrideReason.text.trim();
    if (overridden && justification.length < 3) {
      feedback(
        context,
        'Record a reason for differing from the recommendation.',
      );
      return;
    }
    final savedRemarks = [
      remarks.text.trim(),
      if (overridden) 'Decision-support override: $justification',
    ].where((s) => s.isNotEmpty).join('\n');
    if (savedRemarks.length > 1000) {
      feedback(
        context,
        'Shorten remarks and justification to fit 1000 characters.',
      );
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
          savedRemarks,
    ))
      return;
    if (!mounted) return;
    setState(() => saving = true);
    final account = widget.service.currentAccountId;
    try {
      await widget.service.assign(
        r,
        team!,
        priority,
        deadline!,
        savedRemarks,
        reason.text.trim(),
      );
      if (account != null) {
        try {
          await AdminLocalStore.instance.removeAssignment(account, r.id);
        } catch (_) {}
      }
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
    canPop: allowExit || (!dirty && !saving && !draftBusy),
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
            final recommendation = recommendDepartment(r.category, list);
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
                        FutureBuilder<TriageResult?>(
                          future: assessment,
                          builder: (context, result) {
                            if (result.connectionState !=
                                ConnectionState.done) {
                              return const LinearProgressIndicator();
                            }
                            final suggestion = result.data;
                            if (suggestion == null) {
                              return TextButton(
                                onPressed: () => setState(() {
                                  assessment = loadAssessment();
                                }),
                                child: const Text('Retry priority assessment'),
                              );
                            }
                            return Section(
                              'Decision support',
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${suggestion.priority} recommendation · '
                                    '${suggestion.score}/100',
                                  ),
                                  for (final reason in suggestion.reasons)
                                    Text(reason),
                                  const SizedBox(height: 8),
                                  Text(
                                    recommendation == null
                                        ? 'No category match. Select manually.'
                                        : 'Suggested department: '
                                              '${recommendation['name']}',
                                  ),
                                  const Text(
                                    'Advisory only. Review before assigning.',
                                  ),
                                  OutlinedButton(
                                    onPressed: saving || draftBusy
                                        ? null
                                        : () => setState(() {
                                            priority = suggestion.priority;
                                            if (recommendation != null) {
                                              team =
                                                  recommendation['id']
                                                      as String;
                                            }
                                            deadline =
                                                DateTime.parse(
                                                  dateOnly(campusNow()),
                                                ).add(
                                                  Duration(
                                                    days: targetDays(priority),
                                                  ),
                                                );
                                            dirty = true;
                                          }),
                                    child: const Text(
                                      'Apply suggested selections',
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        Section(
                          'Local assignment draft',
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Saves department, priority and target date '
                                'only. Remarks are not stored locally.',
                              ),
                              Wrap(
                                spacing: 8,
                                children: [
                                  OutlinedButton(
                                    onPressed: saving || draftBusy
                                        ? null
                                        : saveDraft,
                                    child: const Text('Save draft'),
                                  ),
                                  TextButton(
                                    onPressed: saving || draftBusy
                                        ? null
                                        : () => restoreDraft(list),
                                    child: const Text('Restore draft'),
                                  ),
                                ],
                              ),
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
                          key: ValueKey(priority),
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
                        if (requiresOverride(list))
                          TextFormField(
                            controller: overrideReason,
                            enabled: !saving,
                            maxLines: 3,
                            maxLength: 250,
                            decoration: const InputDecoration(
                              labelText: 'Recommendation override reason',
                              helperText: 'Saved in the assignment remarks.',
                              helperMaxLines: 2,
                            ),
                            validator: (v) => (v?.trim().length ?? 0) < 3
                                ? 'Enter a meaningful reason'
                                : null,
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
                        onPressed: saving || draftBusy
                            ? null
                            : () => save(list),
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
