import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../services/admin_decision_rules.dart';
import '../services/admin_decision_service.dart';
import '../services/admin_service.dart';
import '../widgets/admin_widgets.dart';

class BulkAssignment extends StatefulWidget {
  const BulkAssignment({
    super.key,
    required this.service,
    required this.reports,
  });

  final AdminService service;
  final List<Report> reports;

  @override
  State<BulkAssignment> createState() => _BulkAssignmentState();
}

class _AssignmentRow {
  _AssignmentRow(this.report, this.suggestion, this.team, this.deadline);
  final Report report;
  final TriageResult suggestion;
  final Data? team;
  final DateTime deadline;
  bool approved = false;
  String? result;
}

class _BulkAssignmentState extends State<BulkAssignment> {
  late Future<List<_AssignmentRow>> rows;
  bool submitting = false;
  bool finished = false;
  late final String? account;

  @override
  void initState() {
    super.initState();
    account = widget.service.currentAccountId;
    rows = prepare();
  }

  bool get sameAccount =>
      account != null && widget.service.currentAccountId == account;

  Future<List<_AssignmentRow>> prepare() async {
    final teams = await widget.service.teams();
    final result = <_AssignmentRow>[];
    for (final original in widget.reports.take(20)) {
      if (!sameAccount) throw StateError('Session changed');
      final report = await widget.service.report(original.id);
      if (report.status != 'Pending') continue;
      final suggestion = await AdminDecisionService(widget.service)
          .assess(report);
      final team = recommendDepartment(report.category, teams);
      result.add(
        _AssignmentRow(
          report,
          suggestion,
          team,
          DateTime.parse(dateOnly(campusNow()))
              .add(Duration(days: targetDays(suggestion.priority))),
        ),
      );
    }
    return result;
  }

  Future<void> submit(List<_AssignmentRow> all) async {
    if (submitting || finished || !sameAccount) return;
    final selected = all.where((r) => r.approved && r.team != null).toList();
    if (selected.isEmpty) return;
    setState(() => submitting = true);
    try {
      final accepted = await confirmAction(
        context,
        'Confirm bulk assignment',
        'Assign ${selected.length} individually approved pending reports? '
            'Each report is validated and saved separately. '
            'Some may succeed even if others fail.',
      );
      if (!accepted || !mounted || !sameAccount) return;
      for (final item in selected) {
        if (!sameAccount) {
          if (mounted) setState(() => item.result = 'Skipped: session changed');
          continue;
        }
        try {
          final latest = await widget.service.report(item.report.id);
          if (!sameAccount ||
              latest.status != 'Pending' ||
              latest.version != item.report.version) {
            throw StateError('Report changed; review individually');
          }
          final today = DateTime.parse(dateOnly(campusNow()));
          if (item.deadline.isBefore(today)) {
            throw StateError('Target date expired; review individually');
          }
          await widget.service.assign(
            latest,
            item.team!['id'] as String,
            item.suggestion.priority,
            item.deadline,
            'Administrator approved decision-support recommendation in bulk review.',
            '',
          );
          if (mounted) setState(() => item.result = 'Assigned');
        } catch (_) {
          if (mounted) {
            setState(
              () =>
                  item.result = 'Not confirmed; review report before retrying',
            );
          }
        }
      }
      if (mounted) setState(() => finished = true);
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  List<_AssignmentRow> linkCandidates(List<_AssignmentRow> all) {
    final chosen = all.where((r) => r.approved && r.team != null).toList();
    if (chosen.length < 2) return [];
    final groups = recurringIssues(chosen.map((item) => item.report));
    if (groups.length != 1 || groups.single.count != chosen.length ||
        chosen.any((item) => item.team!['id'] != chosen.first.team!['id'])) {
      return [];
    }
    chosen.sort((a, b) {
      final order = priorities.indexOf(b.suggestion.priority)
          .compareTo(priorities.indexOf(a.suggestion.priority));
      return order != 0 ? order : a.deadline.compareTo(b.deadline);
    });
    return chosen;
  }

  Future<void> submitLinked(List<_AssignmentRow> all) async {
    if (submitting || finished || !sameAccount) return;
    final chosen = linkCandidates(all);
    if (chosen.isEmpty) return;
    final strongest = chosen.first;
    final deadline = chosen.map((item) => item.deadline)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    setState(() => submitting = true);
    try {
      final confirmed = await confirmAction(
        context,
        'Confirm same physical issue?',
        'Only link reports if you have verified that they describe the SAME actual fault. '
        'All ${chosen.length} reports will share ${strongest.team!['name']}, '
        '${strongest.suggestion.priority} priority and ${dateOnly(deadline)} deadline. '
        'Future group updates can affect all linked reports. Original student records remain separate.\n\n'
        '${chosen.map((item) => "${item.report.reference}: ${item.report.title}").join("\n")}',
      );
      if (!confirmed || !mounted || !sameAccount) return;
      await widget.service.linkAndAssign(
        chosen.map((item) => item.report).toList(),
        strongest.team!['id'] as String,
        strongest.suggestion.priority,
        deadline,
      );
      if (mounted) setState(() {
        for (final item in chosen) {
          item.result = 'Linked and assigned';
        }
        finished = true;
      });
    } catch (_) {
      if (mounted) {
        feedback(context, 'Group assignment not confirmed. Refresh the report list before retrying.');
        setState(() => finished = true);
      }
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !submitting,
    child: Scaffold(
      appBar: AppBar(title: const Text('Bulk assignment review')),
      body: SafeArea(
        child: FutureBuilder<List<_AssignmentRow>>(
          future: rows,
          builder: (context, state) {
            if (state.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (state.hasError || !state.hasData) {
              return ErrorState(() => setState(() => rows = prepare()));
            }
            final data = state.data!;
            final eligible = data.where((item) => item.team != null).toList();
            final approved = eligible.where((item) => item.approved).length;
            final linkable = linkCandidates(data);
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Only current pending reports with a matching department can '
                  'be approved. Review each recommendation before submitting. '
                  'For different selections, use the individual assignment screen.',
                ),
                const SizedBox(height: 12),
                Text('$approved of ${eligible.length} eligible reports approved'),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: submitting ||
                              finished ||
                              eligible.isEmpty ||
                              approved == eligible.length ||
                              !sameAccount
                          ? null
                          : () => setState(() {
                              for (final item in eligible) {
                                item.approved = true;
                              }
                            }),
                      child: const Text('Approve all eligible'),
                    ),
                    TextButton(
                      onPressed: submitting || finished || approved == 0
                          ? null
                          : () => setState(() {
                              for (final item in data) {
                                item.approved = false;
                              }
                            }),
                      child: const Text('Clear approvals'),
                    ),
                  ],
                ),
                if (data.isEmpty)
                  const Text('No eligible pending reports remain.'),
                for (final item in data)
                  Card(
                    child: CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      value: item.approved,
                      title: Text(item.report.reference),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.report.title),
                          Text(
                            '${item.team?['name'] ?? 'No matching department'} · '
                            '${item.suggestion.priority} · ${dateOnly(item.deadline)}',
                          ),
                          for (final reason in item.suggestion.reasons)
                            Text(reason),
                          if (item.result != null) Text(item.result!),
                        ],
                      ),
                      onChanged: submitting || finished || item.team == null
                          ? null
                          : (value) =>
                                setState(() => item.approved = value ?? false),
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed:
                      submitting || finished || approved == 0 || !sameAccount
                      ? null
                      : () => submit(data),
                  child: Text(
                    submitting ? 'Submitting…' : 'Submit approved reports',
                  ),
                ),
                if (approved >= 2) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: submitting || finished || !sameAccount ||
                            linkable.isEmpty
                        ? null
                        : () => submitLinked(data),
                    icon: const Icon(Icons.link),
                    label: Text('Link & assign ${linkable.length} reports'),
                  ),
                  Text(
                    linkable.isEmpty
                        ? 'Linking requires the same recorded location, category and recommended department.'
                        : 'Only use linking for verified duplicates. The group uses the highest recommended priority and earliest deadline.',
                  ),
                ],
                if (finished)
                  const Text(
                    'Review the individual results. Return to the report list '
                    'to refresh current server state.',
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
