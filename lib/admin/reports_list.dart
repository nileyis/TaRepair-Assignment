import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_service.dart';
import '../services/admin_decision_rules.dart';
import '../services/admin_local_store.dart';
import 'bulk_assignment.dart';
import '../widgets/admin_widgets.dart';
import 'report_details.dart';

class ReportsList extends StatefulWidget {
  final AdminService service;
  final String initialStatus;
  final int filterRequest;
  final bool active;
  const ReportsList({
    super.key,
    required this.service,
    this.initialStatus = 'All',
    this.filterRequest = 0,
    this.active = true,
  });
  @override
  State<ReportsList> createState() => _ReportsListState();
}

class _ReportsListState extends State<ReportsList>
    with VisibleRefresh<ReportsList> {
  final search = TextEditingController();
  Timer? debounce;
  late String status;
  String team = 'All', priority = 'All', sort = 'Newest';
  bool overdue = false,
      urgent = false,
      busy = false,
      more = true,
      failed = false;
  bool stale = false;
  DateTime? from, to;
  List<Report> rows = [];
  List<Data> teams = [];
  Data counts = {};
  int page = 0, generation = 0;
  bool preferencesBusy = false;
  bool selecting = false;
  final selectedIds = <String>{};
  Set<String> bookmarked = {};
  bool bookmarkOnly = false;
  bool bookmarkBusy = false;
  AdminService get service => widget.service;
  ReportFilter get filter => ReportFilter(
    status: status,
    search: search.text,
    team: team,
    priority: priority,
    sort: sort,
    overdue: overdue,
    urgent: urgent,
    from: from,
    to: to,
  );
  @override
  void initState() {
    super.initState();
    status = widget.initialStatus;
    reload();
    unawaited(loadBookmarks());
  }

  @override
  bool get refreshEnabled => widget.active;

  @override
  void didUpdateWidget(covariant ReportsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.filterRequest != oldWidget.filterRequest) {
      debounce?.cancel();
      search.clear();
      status = widget.initialStatus;
      resetAdvancedFilters();
      reload();
    } else if (widget.active && !oldWidget.active) {
      reload(preserveRows: true);
    }
  }

  void resetAdvancedFilters() {
    team = 'All';
    priority = 'All';
    sort = 'Newest';
    overdue = false;
    urgent = false;
    from = null;
    to = null;
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  @override
  Stream<void> get reportChanges => service.reportChanges;

  @override
  Future<void> refreshVisibleData() async {
    if (!busy && !(debounce?.isActive ?? false)) {
      await reload(preserveRows: true);
    }
  }

  Future<void> reload({bool preserveRows = false}) async {
    final token = ++generation;
    final lastPage = preserveRows ? page : 0;
    final currentFilter = filter;
    setState(() {
      busy = true;
      failed = false;
      if (!preserveRows) {
        rows = [];
        selectedIds.clear();
        page = 0;
        more = true;
      }
    });
    try {
      final result = await Future.wait([
        service.reports(currentFilter, pages: lastPage + 1),
        service.statistics(),
        service.teams(),
      ]);
      if (!mounted || generation != token) return;
      setState(() {
        rows = result[0] as List<Report>;
        selectedIds.retainAll(
          rows.where((r) => r.status == 'Pending').map((r) => r.id).toSet(),
        );
        counts = result[1] as Data;
        teams = result[2] as List<Data>;
        more = rows.length == (lastPage + 1) * AdminService.pageSize;
        busy = false;
        stale = false;
      });
    } catch (_) {
      if (mounted && generation == token)
        setState(() {
          failed = rows.isEmpty;
          stale = rows.isNotEmpty;
          busy = false;
        });
    }
  }

  Future<void> loadMore() async {
    if (busy || !more) return;
    final token = generation;
    setState(() => busy = true);
    try {
      final next = await service.reports(filter, page: page + 1);
      if (!mounted || token != generation) return;
      setState(() {
        page++;
        final ids = rows.map((r) => r.id).toSet();
        rows.addAll(next.where((r) => ids.add(r.id)));
        more = next.length == AdminService.pageSize;
        busy = false;
      });
    } catch (_) {
      if (mounted && token == generation) {
        setState(() => busy = false);
        feedback(context, 'Unable to load more reports.');
      }
    }
  }

  Future<void> loadBookmarks() async {
    final account = service.currentAccountId;
    if (account == null) return;
    try {
      final ids = await AdminLocalStore.instance.bookmarks(account);
      if (mounted && service.currentAccountId == account) {
        setState(() => bookmarked = ids);
      }
    } catch (_) {
      if (mounted) feedback(context, 'Local bookmarks unavailable.');
    }
  }

  Future<void> toggleBookmark(Report report) async {
    final account = service.currentAccountId;
    if (account == null || bookmarkBusy) return;
    setState(() => bookmarkBusy = true);
    try {
      final marked = !bookmarked.contains(report.id);
      await AdminLocalStore.instance.setBookmark(account, report.id, marked);
      if (service.currentAccountId != account) {
        await AdminLocalStore.instance.clear(account);
        return;
      }
      if (mounted) {
        setState(() {
          if (marked) {
            bookmarked.add(report.id);
          } else {
            bookmarked.remove(report.id);
          }
        });
      }
    } catch (_) {
      if (mounted) feedback(context, 'Unable to update bookmark.');
    } finally {
      if (mounted) setState(() => bookmarkBusy = false);
    }
  }

  Future<void> saveFilters() async {
    final account = service.currentAccountId;
    if (account == null || preferencesBusy) return;
    setState(() => preferencesBusy = true);
    try {
      await AdminLocalStore.instance.savePreferences(account, {
        'status': status,
        'team': team,
        'priority': priority,
        'sort': sort,
        'overdue': overdue,
        'urgent': urgent,
        'from': from?.toIso8601String(),
        'to': to?.toIso8601String(),
      });
      if (service.currentAccountId != account) {
        await AdminLocalStore.instance.clear(account);
        return;
      }
      if (mounted) feedback(context, 'Filters saved locally.');
    } catch (_) {
      if (mounted) feedback(context, 'Could not save filters.');
    } finally {
      if (mounted) setState(() => preferencesBusy = false);
    }
  }

  Future<void> restoreFilters() async {
    final account = service.currentAccountId;
    if (account == null || preferencesBusy) return;
    setState(() => preferencesBusy = true);
    try {
      final saved = await AdminLocalStore.instance.preferences(account);
      if (!mounted || service.currentAccountId != account) return;
      if (saved.isEmpty) {
        feedback(context, 'No saved filters.');
        return;
      }
      String valid(String key, List<String> options) {
        final value = saved[key];
        return value is String && options.contains(value) ? value : 'All';
      }

      debounce?.cancel();
      setState(() {
        search.clear();
        status = valid('status', ['All', ...statuses]);
        team = valid('team', ['All', ...teams.map((t) => t['id'].toString())]);
        priority = valid('priority', ['All', ...priorities]);
        final value = saved['sort'];
        sort = ['Newest', 'Oldest', 'Priority', 'Deadline'].contains(value)
            ? value as String
            : 'Newest';
        overdue = saved['overdue'] == true;
        urgent = saved['urgent'] == true;
        from = DateTime.tryParse('${saved['from']}');
        to = DateTime.tryParse('${saved['to']}');
        if (from == null || to == null || from!.isAfter(to!)) {
          from = null;
          to = null;
        }
      });
      await reload();
    } catch (_) {
      if (mounted) feedback(context, 'Could not restore filters.');
    } finally {
      if (mounted) setState(() => preferencesBusy = false);
    }
  }

  void selectPending(Iterable<Report> candidates) {
    if (busy || stale || !selecting || (debounce?.isActive ?? false)) return;
    setState(() {
      for (final report in candidates) {
        if (selectedIds.length >= 20) break;
        if (report.status == 'Pending') selectedIds.add(report.id);
      }
    });
  }

  Future<void> openBulk() async {
    final chosen = rows
        .where((r) => selectedIds.contains(r.id) && r.status == 'Pending')
        .toList();
    if (chosen.isEmpty || busy || stale || (debounce?.isActive ?? false)) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BulkAssignment(service: service, reports: chosen),
      ),
    );
    if (!mounted) return;
    setState(() {
      selectedIds.clear();
      selecting = false;
    });
    await reload();
  }

  Future<void> detail(Report r) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ReportDetails(service: service, reportId: r.id),
      ),
    );
    if (mounted) await reload();
  }

  Widget selectField(
    String label,
    String value,
    List<String> options,
    ValueChanged<String?> onChange, {
    Map<String, String> labels = const {},
  }) => DropdownButtonFormField<String>(
    initialValue: options.contains(value) ? value : options.first,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: options
        .map(
          (x) => DropdownMenuItem(
            value: x,
            child: Text(labels[x] ?? x, overflow: TextOverflow.ellipsis),
          ),
        )
        .toList(),
    onChanged: onChange,
  );
  Future<void> filters() async {
    var tm = team, pri = priority, so = sort;
    var od = overdue, ur = urgent;
    var start = from, end = to;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, local) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Filters and sorting',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),

                selectField(
                  'Department',
                  tm,
                  ['All', ...teams.map((t) => t['id'].toString())],
                  (v) => local(() => tm = v!),
                  labels: {
                    for (final t in teams)
                      t['id'].toString(): t['name'].toString(),
                  },
                ),
                const SizedBox(height: 10),
                selectField('Priority', pri, [
                  'All',
                  ...priorities,
                ], (v) => local(() => pri = v!)),
                const SizedBox(height: 10),
                selectField('Sort', so, [
                  'Newest',
                  'Oldest',
                  'Priority',
                  'Deadline',
                ], (v) => local(() => so = v!)),
                SwitchListTile(
                  title: const Text('Overdue only'),
                  value: od,
                  onChanged: (v) => local(() => od = v),
                ),
                SwitchListTile(
                  title: const Text('Urgent active only'),
                  value: ur,
                  onChanged: (v) => local(() => ur = v),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final range = await showDateRangePicker(
                      useRootNavigator: false,
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDateRange: start != null && end != null
                          ? DateTimeRange(start: start!, end: end!)
                          : null,
                    );
                    if (range != null)
                      local(() {
                        start = range.start;
                        end = range.end;
                      });
                  },
                  child: Text(
                    start == null
                        ? 'Submission date range'
                        : dateOnly(start!) + ' to ' + dateOnly(end!),
                  ),
                ),
                TextButton(
                  onPressed: () => local(() {
                    tm = 'All';
                    pri = 'All';
                    so = 'Newest';
                    od = false;
                    ur = false;
                    start = null;
                    end = null;
                  }),
                  child: const Text('Reset advanced filters'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Apply filters'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (apply == true && mounted) {
      setState(() {
        team = tm;
        priority = pri;
        sort = so;
        overdue = od;
        urgent = ur;
        from = start;
        to = end;
      });
      await reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final countKeys = {
      'All': 'total',
      'Pending': 'pending',
      'In Progress': 'in_progress',
      'Resolved': 'resolved',
    };
    final active =
        team != 'All' ||
        priority != 'All' ||
        overdue ||
        urgent ||
        from != null ||
        sort != 'Newest';
    final visible = bookmarkOnly
        ? rows.where((r) => bookmarked.contains(r.id)).toList()
        : rows;
    final shown = selecting
        ? visible.where((r) => r.status == 'Pending').toList()
        : visible;
    final related = selecting
        ? recurringIssues(shown)
            .where((issue) =>
                issue.reports.any((r) => selectedIds.contains(r.id)))
            .expand((issue) => issue.reports)
            .toList()
        : <Report>[];
    final selectionReady = !busy && !stale && !(debounce?.isActive ?? false);
    final canSelect = selectionReady && selectedIds.length < 20;
    final hasUnselected = shown.any((r) => !selectedIds.contains(r.id));
    final hasRelated = related.any((r) => !selectedIds.contains(r.id));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          selecting ? 'Select pending reports' : 'Maintenance reports',
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'save') {
                unawaited(saveFilters());
              } else if (value == 'restore') {
                unawaited(restoreFilters());
              } else if (value == 'bookmarks') {
                setState(() => bookmarkOnly = !bookmarkOnly);
              } else {
                final entering = !selecting;
                debounce?.cancel();
                setState(() {
                  selecting = entering;
                  selectedIds.clear();
                  if (entering) {
                    status = 'Pending';
                    search.clear();
                    bookmarkOnly = false;
                    resetAdvancedFilters();
                  }
                });
                if (entering) unawaited(reload());
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'save',
                enabled: !preferencesBusy && !selecting,
                child: const Text('Save current filters'),
              ),
              PopupMenuItem(
                value: 'restore',
                enabled: !preferencesBusy && !selecting,
                child: const Text('Restore saved filters'),
              ),
              PopupMenuItem(
                value: 'bookmarks',
                enabled: !selecting,
                child: Text(
                  bookmarkOnly
                      ? 'Show all loaded reports'
                      : 'Show bookmarked reports',
                ),
              ),
              PopupMenuItem(
                value: 'bulk',
                child: Text(selecting ? 'Cancel selection' : 'Bulk assignment'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) {
                        debounce?.cancel();
                        reload();
                      },
                      onChanged: (_) {
                        debounce?.cancel();
                        generation++;
                        setState(() {});
                        debounce = Timer(
                          const Duration(milliseconds: 350),
                          reload,
                        );
                      },
                      decoration: InputDecoration(
                        hintText: 'Search reports',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  search.clear();
                                  debounce?.cancel();
                                  reload();
                                },
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Advanced filters',
                    onPressed: filters,
                    icon: Badge(
                      isLabelVisible: active,
                      child: const Icon(Icons.tune_rounded),
                    ),
                  ),
                ],
              ),
            ),
            if (!selecting)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: ['All', ...statuses]
                    .map(
                      (v) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          showCheckmark: false,
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          label: Text(
                            v +
                                ' (' +
                                (counts[countKeys[v]] ?? 0).toString() +
                                ')',
                          ),
                          selected: status == v,
                          onSelected: (_) {
                            setState(() => status = v);
                            reload();
                          },
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            if (active)
              TextButton.icon(
                onPressed: () {
                  setState(resetAdvancedFilters);
                  reload();
                },
                icon: const Icon(Icons.clear_all),
                label: const Text('Clear advanced filters'),
              ),
            if (selecting)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    Text('${selectedIds.length}/20 selected · loaded pending reports'),
                    Wrap(
                      spacing: 6,
                      children: [
                        OutlinedButton(
                          onPressed: canSelect && hasUnselected
                              ? () => selectPending(shown)
                              : null,
                          child: const Text('Select all loaded'),
                        ),
                        OutlinedButton(
                          onPressed: canSelect && hasRelated
                              ? () => selectPending(related)
                              : null,
                          child: const Text('Select related'),
                        ),
                        TextButton(
                          onPressed: selectedIds.isEmpty
                              ? null
                              : () => setState(selectedIds.clear),
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                    const Text(
                      'Select a report, then Select related to add reports with the same recorded location and category.',
                      style: TextStyle(fontSize: 12),
                    ),
                    FilledButton.icon(
                      onPressed: !selectionReady || selectedIds.isEmpty
                          ? null
                          : openBulk,
                      icon: const Icon(Icons.assignment_outlined),
                      label: Text('Review ${selectedIds.length} selected reports'),
                    ),
                  ],
                ),
              ),
            if (stale) StaleDataNotice(() => reload(preserveRows: true)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                '${shown.length} shown / ${rows.length} loaded${more ? " · more available" : ""} · status counts are campus totals',
              ),
            ),
            const SizedBox(height: 6),
            const Divider(height: 1),
            Expanded(
              child: failed
                  ? ErrorState(reload)
                  : busy && rows.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: reload,
                      child: ListView.builder(
                        primary: false,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        itemCount: shown.isEmpty
                            ? 1 + (more && !busy ? 1 : 0)
                            : shown.length + (busy || more ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (shown.isEmpty && i == 0) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 52),
                              child: Column(
                                children: [
                                  Icon(Icons.search_off_rounded, size: 36),
                                  SizedBox(height: 12),
                                  Text('No matching reports.'),
                                ],
                              ),
                            );
                          }
                          if (i < shown.length) {
                            final report = shown[i];
                            if (selecting) {
                              return CheckboxListTile(
                                value: selectedIds.contains(report.id),
                                title: Text(report.reference),
                                subtitle: Text(
                                  '${report.title} · ${report.location} · ${report.category}',
                                ),
                                onChanged: !selectionReady ||
                                        (!selectedIds.contains(report.id) &&
                                            selectedIds.length >= 20)
                                    ? null
                                    : (value) => setState(() {
                                        if (value == true) {
                                          selectedIds.add(report.id);
                                        } else {
                                          selectedIds.remove(report.id);
                                        }
                                      }),
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: ReportCard(
                                    report,
                                    () => detail(report),
                                  ),
                                ),
                                IconButton(
                                  tooltip: bookmarked.contains(report.id)
                                      ? 'Remove bookmark'
                                      : 'Bookmark report',
                                  onPressed: bookmarkBusy
                                      ? null
                                      : () => toggleBookmark(report),
                                  icon: Icon(
                                    bookmarked.contains(report.id)
                                        ? Icons.bookmark
                                        : Icons.bookmark_border,
                                  ),
                                ),
                              ],
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.all(12),
                            child: busy
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : OutlinedButton(
                                    onPressed: loadMore,
                                    child: const Text('Load more'),
                                  ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
