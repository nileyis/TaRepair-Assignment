import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/student_report.dart';
import '../models/timeline_entry.dart';
import '../providers/student_report_provider.dart';
import '../widgets/report_card.dart';
import '../widgets/report_photo.dart';
import '../widgets/status_badge.dart';
import '../widgets/status_timeline.dart';
import 'track_status_screen.dart';

class ReportDetailsScreen extends StatefulWidget {
  final String reportId;

  const ReportDetailsScreen({super.key, required this.reportId});

  @override
  State<ReportDetailsScreen> createState() => _ReportDetailsScreenState();
}

class _ReportDetailsScreenState extends State<ReportDetailsScreen> {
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
        appBar: AppBar(title: const Text('Report Details')),
        body: const Center(child: Text('Report not found')),
      );
    }
    _loadTimelineIfChanged(report);

    final reportedOn = report.createdAt == null
        ? '-'
        : DateFormat('d MMM yyyy, h:mm a').format(report.createdAt!);
    final count = report.confirmations;

    return Scaffold(
      appBar: AppBar(title: const Text('Report Details')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _PhotoHeader(report: report),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  report.title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(report.status),
            ],
          ),
          const SizedBox(height: 10),
          _InfoRow(icon: Icons.place_outlined, text: report.location),
          if (report.hasLocation)
            _InfoRow(
              icon: Icons.my_location,
              text:
                  'GPS: ${report.latitude!.toStringAsFixed(5)}, ${report.longitude!.toStringAsFixed(5)}',
            ),
          _InfoRow(icon: categoryIcon(report.category), text: report.category),
          _InfoRow(
            icon: Icons.calendar_today_outlined,
            text: 'Reported on $reportedOn',
          ),
          _InfoRow(icon: Icons.tag, text: 'Report ID: ${report.reference}'),
          const SizedBox(height: 16),
          const Text(
            'Description',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary
                  .withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(report.description),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.people_outline, size: 20, color: Colors.black54),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  count == 1
                      ? '1 other student has the same issue'
                      : '$count other students have the same issue',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Progress Timeline',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<TimelineEntry>>(
            future: _timeline,
            builder: (context, snapshot) => StatusTimeline(
              report: report,
              entries: snapshot.data ?? const [],
              showUpcoming: false,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => TrackStatusScreen(reportId: report.id),
              ),
            ),
            icon: const Icon(Icons.timeline),
            label: const Text('Track Status'),
          ),
        ],
      ),
    );
  }
}

class _PhotoHeader extends StatelessWidget {
  final StudentReport report;

  const _PhotoHeader({required this.report});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    if (report.imagePath == null) {
      return Container(
        height: 180,
        decoration: BoxDecoration(
          color: primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(categoryIcon(report.category), size: 56, color: primary),
            const SizedBox(height: 8),
            const Text(
              'No photo added',
              style: TextStyle(color: Colors.black54),
            ),
          ],
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ReportPhoto(
        report.imagePath!,
        width: double.infinity,
        height: 220,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.black54),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: const TextStyle(color: Colors.black87)),
          ),
        ],
      ),
    );
  }
}
