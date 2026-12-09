import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../navigation/visible_refresh.dart';
import '../services/admin_service.dart';
import '../theme/app_theme.dart';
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
  String category = 'All', team = 'All', priority = 'All', sort = 'Newest';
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
  AdminService get service => widget.service;
  ReportFilter get filter => ReportFilter(
    status: status,
    search: search.text,
    category: category,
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
    category = 'All';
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
    var cat = category, tm = team, pri = priority, so = sort;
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
                selectField('Category', cat, [
                  'All',
                  ...categories,
                ], (v) => local(() => cat = v!)),
                const SizedBox(height: 10),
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
                    cat = 'All';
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
        category = cat;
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
        category != 'All' ||
        team != 'All' ||
        priority != 'All' ||
        overdue ||
        urgent ||
        from != null ||
        sort != 'Newest';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Maintenance reports'),
        actions: [
          IconButton(
            tooltip: 'Refresh reports',
            onPressed: reload,
            icon: const Icon(Icons.refresh_rounded),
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
            if (stale) StaleDataNotice(() => reload(preserveRows: true)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text('${rows.length} loaded${more ? " · more available" : ""} · status counts are campus totals'),
            ),
            const SizedBox(height: 6),
            const Divider(height: 1, color: AppTheme.border),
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
                        itemCount: rows.isEmpty
                            ? 1
                            : rows.length + (busy || more ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (rows.isEmpty) {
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
                          if (i < rows.length)
                            return ReportCard(rows[i], () => detail(rows[i]));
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
