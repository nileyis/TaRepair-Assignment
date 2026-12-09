import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/student_report.dart';
import '../models/timeline_entry.dart';
import '../providers/student_report_provider.dart';
import '../widgets/status_badge.dart';
import '../widgets/status_timeline.dart';

class TrackStatusScreen extends StatefulWidget {
  final String reportId;

  const TrackStatusScreen({super.key, required this.reportId});

  @override
  State<TrackStatusScreen> createState() => _TrackStatusScreenState();
}

class _TrackStatusScreenState extends State<TrackStatusScreen> {
  Future<List<TimelineEntry>>? _timeline;
  DateTime? _loadedVersion;

  void _loadTimelineIfChanged(StudentReport report) {
    if (_timeline != null && _loadedVersion == report.updatedAt) return;
    _loadedVersion = report.updatedAt;
    _timeline = context.read<StudentReportProvider>().timelineFor(report.id);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentReportProvider>();
    final report = provider.findMine(widget.reportId);

    if (report == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Track Status')),
        body: const Center(child: Text('Report not found')),
      );
    }
    _loadTimelineIfChanged(report);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Track Status'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              children: [
                Icon(
                  provider.offline ? Icons.cloud_off : Icons.circle,
                  size: 10,
                  color: provider.offline ? Colors.orange : Colors.green,
                ),
                const SizedBox(width: 6),
                Text(provider.offline ? 'Offline' : 'Live'),
              ],
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: provider.loadReports,
        child: FutureBuilder<List<TimelineEntry>>(
          future: _timeline,
          builder: (context, snapshot) {
            final entries = snapshot.data ?? const <TimelineEntry>[];
            final stage = trackingSteps[reachedStep(report, entries)];
            final color = StatusBadge.colorFor(stage);
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  report.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${report.reference} · ${report.location}',
                  style: const TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: StatusTimeline(report: report, entries: entries),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: color.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.build, color: Colors.white),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Current Status',
                            style: TextStyle(color: Colors.black54),
                          ),
                          Text(
                            stage,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
