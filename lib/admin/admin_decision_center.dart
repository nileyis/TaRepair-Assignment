import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_decision_rules.dart';
import '../services/admin_decision_service.dart';
import '../services/admin_local_store.dart';
import '../services/admin_service.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_widgets.dart';
import 'report_details.dart';

class AdminDecisionCenter extends StatefulWidget {
  const AdminDecisionCenter({super.key, required this.service});
  final AdminService service;

  @override
  State<AdminDecisionCenter> createState() => _AdminDecisionCenterState();
}

class _AdminDecisionCenterState extends State<AdminDecisionCenter>
    with VisibleRefresh<AdminDecisionCenter> {
  DecisionSnapshot? snapshot;
  Data? cached;
  bool loading = false;
  bool cacheUnavailable = false;
  String? error;
  String priority = 'All';
  String category = 'All';
  late final String account;

  @override
  Stream<void> get reportChanges => widget.service.reportChanges;

  @override
  void initState() {
    super.initState();
    account = widget.service.client.auth.currentUser?.id ?? '';
    unawaited(refreshVisibleData());
  }

  bool get sameAccount =>
      account.isNotEmpty &&
      widget.service.client.auth.currentUser?.id == account;

  @override
  Future<void> refreshVisibleData() async {
    if (!mounted || loading || !sameAccount) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final next = await AdminDecisionService(widget.service).load();
      if (!mounted || !sameAccount) return;
      setState(() {
        snapshot = next;
        cached = null;
        cacheUnavailable = false;
      });
      try {
        await AdminLocalStore.instance.saveSnapshot(account, next.aggregates);
        if (!sameAccount) await AdminLocalStore.instance.clear(account);
      } catch (_) {
        if (mounted) setState(() => cacheUnavailable = true);
      }
    } catch (e) {
      Data? offline;
      final networkError =
          e is SocketException ||
          e is TimeoutException ||
          e.runtimeType.toString() == 'ClientException';
      if (networkError && sameAccount) {
        try {
          offline = await AdminLocalStore.instance.snapshot(account);
        } catch (_) {}
      }
      if (!mounted || !sameAccount) return;
      setState(() {
        snapshot = null;
        cached = offline;
        error = networkError
            ? 'Unable to reach the server.'
            : 'Unable to verify or load decision data. Retry online.';
      });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> openReport(Report report) async {
    if (!sameAccount) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            ReportDetails(service: widget.service, reportId: report.id),
      ),
    );
    if (mounted) await refreshVisibleData();
  }

  Future<void> copySummary(DecisionSnapshot data) async {
    if (!sameAccount) return;
    await Clipboard.setData(
      ClipboardData(text: aggregateCsv(data.categoryCounts)),
    );
    if (mounted) feedback(context, 'Aggregate CSV copied. No student data.');
  }

  @override
  Widget build(BuildContext context) {
    final data = sameAccount ? snapshot : null;
    final offline = sameAccount ? cached : null;
    final summary = data?.aggregates ?? offline;
    final active = data?.active ?? <DecisionReport>[];
    final filtered = active
        .where(
          (item) =>
              (priority == 'All' || item.triage.priority == priority) &&
              (category == 'All' || item.report.category == category),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Decision centre'),
        actions: [
          IconButton(
            tooltip: 'Refresh decision data',
            onPressed: loading ? null : refreshVisibleData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refreshVisibleData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Maintenance intelligence',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            const Text(
              'Advisory insights from up to 600 latest reports submitted '
              'within 90 days. Decisions remain with the administrator.',
            ),
            const SizedBox(height: 12),
            if (loading) const LinearProgressIndicator(),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!),
              TextButton(
                onPressed: loading ? null : refreshVisibleData,
                child: const Text('Retry online'),
              ),
            ],
            if (offline != null)
              Text(
                'Offline aggregate snapshot · '
                '${displayDate(offline['saved_at'])}. '
                'Report details and changes require a connection.',
              ),
            if (data != null)
              Text('Last synchronized: ${displayDate(data.fetchedAt)}'),
            if (cacheUnavailable)
              const Text('Local cache could not be saved on this device.'),
            if (summary != null) ...[
              const SizedBox(height: 12),
              _SummaryCard(summary: summary),
            ],
            if (data != null) ...[
              const SizedBox(height: 16),
              Section(
                'Triage queue',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Recommended priority, not assigned priority.'),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final value in ['All', ...priorities])
                          ChoiceChip(
                            label: Text(value),
                            selected: priority == value,
                            onSelected: (_) =>
                                setState(() => priority = value),
                          ),
                      ],
                    ),
                    DropdownButton<String>(
                      isExpanded: true,
                      value: category,
                      items: [
                        for (final value in ['All', ...categories])
                          DropdownMenuItem(value: value, child: Text(value)),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => category = value);
                      },
                    ),
                    Text('${filtered.length} matching open reports'),
                    if (filtered.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('No matching reports.'),
                      ),
                    for (final item in filtered.take(40))
                      _TriageTile(
                        item: item,
                        teams: data.teams,
                        onOpen: () => openReport(item.report),
                      ),
                    if (filtered.length > 40)
                      const Text('Showing first 40. Refine the filters.'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Section(
                'Campus GPS overview',
                _LocationPlot(
                  items: filtered,
                  onOpen: openReport,
                ),
              ),
              const SizedBox(height: 16),
              Section(
                'Preventive maintenance',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Repeated reports at the same recorded location and '
                      'category may warrant inspection. They are not '
                      'automatically treated as duplicates.',
                    ),
                    for (final issue in recurringIssues(
                      data.rows.map((item) => item.report),
                    ).take(10))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(issue.location),
                        subtitle: Text(issue.category),
                        trailing: Text('${issue.count} reports'),
                      ),
                    if (recurringIssues(
                      data.rows.map((item) => item.report),
                    ).isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text('No repeat groups in this sample.'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Section(
                'Aggregate reporting',
                Column(
                  children: [
                    for (final entry in data.categoryCounts.entries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.key),
                        trailing: Text('${entry.value}'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => copySummary(data),
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Copy category CSV'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});
  final Data summary;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${summary['total']} reports in sample',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 12,
            children: [
              Text('${summary['active']} open'),
              Text('${summary['urgent']} urgent recommendations'),
              Text('${summary['recurring']} repeat groups'),
            ],
          ),
        ],
      ),
    ),
  );
}

class _TriageTile extends StatelessWidget {
  const _TriageTile({
    required this.item,
    required this.teams,
    required this.onOpen,
  });
  final DecisionReport item;
  final List<Data> teams;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final team = recommendDepartment(item.report.category, teams);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(item.report.reference),
      subtitle: Text(
        '${item.report.title} · ${item.triage.score}/100',
      ),
      trailing: StatusBadge(item.triage.priority),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '${item.report.location} · ${item.votes} confirmations',
          ),
        ),
        const SizedBox(height: 8),
        for (final reason in item.triage.reasons)
          Align(alignment: Alignment.centerLeft, child: Text(reason)),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: item.triage.score / 100),
        const SizedBox(height: 8),
        Text(
          team == null
              ? 'No category-matched department. Review manually.'
              : 'Suggested: ${team['name']} · '
                    '${team['active_count'] ?? 0} open · '
                    '${team['overdue_count'] ?? 0} overdue',
        ),
        Text(
          'Suggested target: ${targetDays(item.triage.priority)} '
          'day(s) from today; not an official service commitment.',
        ),
        TextButton(onPressed: onOpen, child: const Text('Open report')),
      ],
    );
  }
}

class _LocationPlot extends StatelessWidget {
  const _LocationPlot({required this.items, required this.onOpen});
  final List<DecisionReport> items;
  final ValueChanged<Report> onOpen;

  @override
  Widget build(BuildContext context) {
    final located = items.where((item) => item.hasLocation).toList();
    final groups = <(int, int), List<DecisionReport>>{};
    for (final item in located) {
      final key = (
        (item.latitude! * 2000).round(),
        (item.longitude! * 2000).round(),
      );
      groups.putIfAbsent(key, () => []).add(item);
    }
    final latitudes = groups.keys.map((key) => key.$1).toList();
    final longitudes = groups.keys.map((key) => key.$2).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${located.length} with GPS · '
          '${items.length - located.length} without GPS',
        ),
        const Text(
          'Relative coordinate plot, north up. Nearby points are grouped '
          'on an approximate 55 m grid. Not a navigation map.',
        ),
        const SizedBox(height: 12),
        if (groups.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              const height = 210.0;
              final minLat = latitudes.reduce(math.min);
              final maxLat = latitudes.reduce(math.max);
              final minLon = longitudes.reduce(math.min);
              final maxLon = longitudes.reduce(math.max);
              double position(int value, int min, int max) =>
                  max == min ? 0.5 : (value - min) / (max - min);
              return Container(
                height: height,
                decoration: BoxDecoration(
                  color: AppTheme.border.withValues(alpha: 0.25),
                  border: Border.all(color: AppTheme.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  children: [
                    const Positioned(
                      top: 4,
                      left: 8,
                      child: Text('N ↑'),
                    ),
                    for (final entry in groups.entries)
                      Positioned(
                        left:
                            8 +
                            position(entry.key.$2, minLon, maxLon) *
                                math.max(0.0, width - 60),
                        top:
                            24 +
                            (1 - position(entry.key.$1, minLat, maxLat)) *
                                (height - 76),
                        child: Semantics(
                          label: '${entry.value.length} reports at location',
                          child: InkWell(
                            onTap: () => showModalBottomSheet<void>(
                              context: context,
                              builder: (context) => SafeArea(
                                child: ListView(
                                  shrinkWrap: true,
                                  children: [
                                    for (final item in entry.value)
                                      ListTile(
                                        title: Text(item.report.reference),
                                        subtitle: Text(item.report.location),
                                        onTap: () {
                                          Navigator.pop(context);
                                          onOpen(item.report);
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            child: CircleAvatar(
                              radius: 17,
                              backgroundColor: entry.value.any(
                                (item) => item.triage.priority == 'Urgent',
                              )
                                  ? Colors.red.shade800
                                  : AppTheme.blue,
                              foregroundColor: Colors.white,
                              child: Text('${entry.value.length}'),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          )
        else
          const Text('No recorded GPS locations for the current filter.'),
        for (final item in located.take(10))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(item.report.location),
            subtitle: Text(item.report.reference),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onOpen(item.report),
          ),
      ],
    );
  }
}
