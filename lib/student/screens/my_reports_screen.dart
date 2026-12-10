import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/student_report.dart';
import '../providers/student_report_provider.dart';
import '../widgets/report_card.dart';
import 'report_details_screen.dart';

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  static const List<String> filters = [
    'All',
    'Pending',
    'In Progress',
    'Resolved',
  ];

  final _searchController = TextEditingController();
  String _filter = 'All';
  String _query = '';
  bool _showAll = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesFilter(StudentReport report, String filter) {
    switch (filter) {
      case 'Pending':
        return report.status == 'Pending';
      case 'In Progress':
        return report.status == 'In Progress';
      case 'Resolved':
        return report.status == 'Resolved';
      default:
        return true;
    }
  }

  bool _matchesSearch(StudentReport report) {
    if (_query.isEmpty) return true;
    return report.title.toLowerCase().contains(_query) ||
        report.location.toLowerCase().contains(_query);
  }

  Future<void> _confirm(
    StudentReportProvider provider,
    StudentReport report,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await provider.confirm(report);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Thanks! We added you to this report.'
              : 'Could not add you. Please try again.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentReportProvider>();
    final all = _showAll ? provider.communityReports : provider.myReports;
    final visible = all
        .where((r) => _matchesFilter(r, _filter))
        .where(_matchesSearch)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_showAll ? 'Everyone\'s Reports' : 'My Reports'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.person_outline),
                    label: Text('Mine'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.groups_outlined),
                    label: Text('Everyone'),
                  ),
                ],
                selected: {_showAll},
                onSelectionChanged: (value) =>
                    setState(() => _showAll = value.first),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final f in filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        '$f (${all.where((r) => _matchesFilter(r, f)).length})',
                      ),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by title or location',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: provider.loadReports,
              child: _buildList(provider, visible),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(
    StudentReportProvider provider,
    List<StudentReport> visible,
  ) {
    if (provider.loading && provider.myReports.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (visible.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 120),
          Center(
            child: Text(
              'No reports found',
              style: TextStyle(color: Colors.black54),
            ),
          ),
        ],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: visible.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final report = visible[index];
        return ReportCard(
          report: report,
          showMeToo: _showAll,
          onMeToo: provider.canConfirm(report)
              ? () => _confirm(provider, report)
              : null,
          onTap: report.isMine
              ? () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReportDetailsScreen(reportId: report.id),
                  ),
                )
              : null,
        );
      },
    );
  }
}
