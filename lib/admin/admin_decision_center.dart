import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_decision_rules.dart';
import '../services/admin_decision_service.dart';
import '../services/admin_local_store.dart';
import '../services/admin_service.dart';
import '../services/admin_summary_export.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_widgets.dart';
import 'report_details.dart';
import 'bulk_assignment.dart';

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
  String status = 'Open';
  bool showBasemap = false;
  bool exporting = false;
  bool? connected;
  StreamSubscription<List<ConnectivityResult>>? connection;
  late final String account;

  @override
  Stream<void> get reportChanges => widget.service.reportChanges;

  @override
  void initState() {
    super.initState();
    account = widget.service.currentAccountId ?? '';
    connection = Connectivity().onConnectivityChanged.listen(
      updateConnection,
      onError: (Object _) {},
    );
    unawaited(
      Connectivity()
          .checkConnectivity()
          .then(updateConnection)
          .catchError((Object _) {}),
    );
    unawaited(refreshVisibleData());
  }

  void updateConnection(List<ConnectivityResult> results) {
    if (!mounted) return;
    final online = results.any((value) => value != ConnectivityResult.none);
    final reconnected = connected == false && online;
    setState(() => connected = online);
    if (reconnected && ModalRoute.of(context)?.isCurrent == true) {
      unawaited(refreshVisibleData());
    }
  }

  @override
  void dispose() {
    unawaited(connection?.cancel());
    super.dispose();
  }

  bool get sameAccount =>
      account.isNotEmpty && widget.service.currentAccountId == account;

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
          connected == false ||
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

  Future<void> reviewRecurringGroup(RecurringIssue issue) async {
    if (!sameAccount || loading) return;
    final pending = issue.reports
        .where((report) => report.status == 'Pending')
        .take(20)
        .toList();
    if (pending.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            BulkAssignment(service: widget.service, reports: pending),
      ),
    );
    if (mounted && sameAccount) await refreshVisibleData();
  }

  Future<void> copySummary(DecisionSnapshot data) async {
    if (!sameAccount) return;
    await Clipboard.setData(
      ClipboardData(text: aggregateCsv(data.categoryCounts)),
    );
    if (mounted) feedback(context, 'Aggregate CSV copied. No student data.');
  }

  Future<void> shareSummary(DecisionSnapshot data, bool pdf) async {
    if (!sameAccount || exporting) return;
    setState(() => exporting = true);
    try {
      await AdminSummaryExport.share(
        counts: data.categoryCounts,
        fetchedAt: data.fetchedAt,
        pdf: pdf,
      );
    } catch (_) {
      if (mounted) feedback(context, 'Unable to prepare or share the export.');
    } finally {
      if (mounted) setState(() => exporting = false);
    }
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
    final mapItems = (data?.rows ?? <DecisionReport>[])
        .where(
          (item) =>
              (status == 'All' ||
                  (status == 'Open' && item.report.status != 'Resolved') ||
                  item.report.status == status) &&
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
            if (connected != null)
              Text(
                connected!
                    ? 'Network available · server checked on refresh'
                    : 'No network connection',
              ),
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
            if (offline != null) ...[
              const SizedBox(height: 16),
              Section(
                'Offline triage snapshot',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Read-only cached references. Titles, locations, photos and reporter details are excluded.',
                    ),
                    for (final raw
                        in (offline['report_summaries'] as List? ?? const []))
                      if (raw is Map)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${raw['reference']}'),
                          subtitle: Text(
                            '${raw['category']} · ${raw['status']}',
                          ),
                          trailing: StatusBadge(
                            '${raw['recommended_priority']}',
                          ),
                        ),
                    if ((offline['report_summaries'] as List? ?? const [])
                        .isEmpty)
                      const Text('No cached open-report summaries.'),
                  ],
                ),
              ),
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
                            onSelected: (_) => setState(() => priority = value),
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Map follows the priority and category filters above.',
                    ),
                    DropdownButton<String>(
                      value: status,
                      isExpanded: true,
                      items: [
                        for (final value in ['Open', 'All', ...statuses])
                          DropdownMenuItem(value: value, child: Text(value)),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => status = value);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Online geographic basemap'),
                      subtitle: const Text(
                        'Requests map-area tiles from OpenStreetMap. Report content stays on-device.',
                      ),
                      value: showBasemap,
                      onChanged: (value) => setState(() => showBasemap = value),
                    ),
                    _LocationPlot(
                      items: mapItems,
                      onOpen: openReport,
                      showBasemap: showBasemap,
                    ),
                  ],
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
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(issue.location),
                        subtitle: Text(
                          '${issue.category} · ${issue.count} reports\n'
                          '${issue.reports.where((r) => r.status != 'Resolved').length} open · '
                          '${issue.reports.where((r) => r.overdue && r.status != 'Resolved').length} overdue',
                        ),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              issue.reports.any((r) => r.status != 'Resolved')
                                  ? 'Review outstanding issues together and consider a preventive inspection.'
                                  : 'All reports resolved. Review the history for repeated failures.',
                            ),
                          ),
                          if (issue.reports.any((r) => r.status == 'Pending'))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: OutlinedButton.icon(
                                onPressed: loading || !sameAccount
                                    ? null
                                    : () => reviewRecurringGroup(issue),
                                icon: const Icon(Icons.assignment_outlined),
                                label: Text(
                                  'Review pending group (${math.min(20, issue.reports.where((r) => r.status == 'Pending').length)})',
                                ),
                              ),
                            ),
                          for (final report in issue.reports)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(report.title),
                              subtitle: Text(
                                '${report.reference} · ${report.status}',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => openReport(report),
                            ),
                        ],
                      ),
                    if (recurringIssues(data.rows.map((item) => item.report))
                        .isEmpty)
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
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: exporting
                              ? null
                              : () => shareSummary(data, false),
                          icon: const Icon(Icons.share_outlined),
                          label: const Text('Share CSV'),
                        ),
                        OutlinedButton.icon(
                          onPressed: exporting
                              ? null
                              : () => shareSummary(data, true),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('Share PDF'),
                        ),
                      ],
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
      subtitle: Text('${item.report.title} · ${item.triage.score}/100'),
      trailing: StatusBadge(item.triage.priority),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text('${item.report.location} · ${item.votes} confirmations'),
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
  const _LocationPlot({
    required this.items,
    required this.onOpen,
    required this.showBasemap,
  });
  final bool showBasemap;
  final List<DecisionReport> items;
  final ValueChanged<Report> onOpen;

  Color markerColor(List<DecisionReport> group) {
    if (group.any((item) => item.triage.priority == 'Urgent'))
      return const Color(0xFFB91C1C);
    if (group.any((item) => item.triage.priority == 'High'))
      return const Color(0xFFB45309);
    if (group.any((item) => item.triage.priority == 'Medium'))
      return AppTheme.blue;
    return const Color(0xFF176C53);
  }

  void showGroup(BuildContext context, List<DecisionReport> group) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final item in group)
              ListTile(
                title: Text(item.report.reference),
                subtitle: Text(item.report.location),
                trailing: StatusBadge(item.triage.priority),
                onTap: () {
                  Navigator.pop(sheetContext);
                  onOpen(item.report);
                },
              ),
          ],
        ),
      ),
    );
  }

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
        const Text(
          'Highest recommendation per cluster: red urgent, amber high, blue medium, green low.',
        ),
        if (groups.isNotEmpty && showBasemap)
          SizedBox(
            height: 300,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: LatLng(
                  groups.keys.first.$1 / 2000,
                  groups.keys.first.$2 / 2000,
                ),
                initialZoom: 15,
                maxZoom: 19,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'my.edu.tarepair',
                  maxNativeZoom: 19,
                ),
                MarkerLayer(
                  markers: [
                    for (final entry in groups.entries)
                      Marker(
                        point: LatLng(entry.key.$1 / 2000, entry.key.$2 / 2000),
                        width: 38,
                        height: 38,
                        child: InkWell(
                          onTap: () => showGroup(context, entry.value),
                          child: CircleAvatar(
                            backgroundColor: markerColor(entry.value),
                            foregroundColor: Colors.white,
                            child: Text('${entry.value.length}'),
                          ),
                        ),
                      ),
                  ],
                ),
                const SimpleAttributionWidget(
                  source: Text(
                    '© OpenStreetMap contributors',
                    style: TextStyle(color: Colors.black87),
                  ),
                ),
              ],
            ),
          )
        else if (groups.isNotEmpty)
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
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  children: [
                    const Positioned(top: 4, left: 8, child: Text('N ↑')),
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
                              backgroundColor: markerColor(entry.value),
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
