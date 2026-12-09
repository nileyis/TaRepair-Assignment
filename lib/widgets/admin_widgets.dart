import 'package:material_ui/material_ui.dart';

import '../models/report.dart';
import '../services/admin_service.dart';
import '../theme/app_theme.dart';

String friendlyError(Object error) {
  if (error is StateError) return error.message.toString();
  return 'Unable to complete the operation. Check your connection and refresh before retrying.';
}

void feedback(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));

class StatusBadge extends StatelessWidget {
  final String text;
  const StatusBadge(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    final color = switch (text) {
      'Pending' => const Color(0xFF8A5800),
      'In Progress' || 'Medium' => const Color(0xFF1565C0),
      'Resolved' => const Color(0xFF176C37),
      'High' => const Color(0xFF9A4B00),
      'Urgent' || 'Overdue' => const Color(0xFFB3261E),
      _ => const Color(0xFF475569),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class Section extends StatelessWidget {
  final String title;
  final Widget child;
  const Section(this.title, this.child, {super.key});
  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: Color(0xFFE2E8F0)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

class ErrorState extends StatelessWidget {
  final VoidCallback retry;
  const ErrorState(this.retry, {super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 44),
          const SizedBox(height: 12),
          const Text(
            'Unable to load data. Check your connection and session.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: retry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

class ReportCard extends StatelessWidget {
  final Report report;
  final VoidCallback onTap;
  const ReportCard(this.report, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (icon, accent) = switch (report.category) {
      'Electrical' => (Icons.bolt_rounded, const Color(0xFF865008)),
      'Plumbing' => (Icons.water_drop_outlined, AppTheme.blue),
      'Cleaning' => (Icons.cleaning_services_outlined, const Color(0xFF176C53)),
      _ => (Icons.build_outlined, AppTheme.navy),
    };
    final metadataStyle = text.bodySmall?.copyWith(color: AppTheme.muted);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: accent, size: 21),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(report.reference, style: metadataStyle),
                        const SizedBox(height: 3),
                        Text(report.title, style: text.titleMedium),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppTheme.muted,
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                '${report.location} · ${report.category}',
                style: metadataStyle,
              ),
              const SizedBox(height: 4),
              Text(
                displayDate(report.data['created_at']),
                style: metadataStyle,
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  StatusBadge(report.status),
                  if (report.priority != null) StatusBadge(report.priority!),
                  if (report.overdue) const StatusBadge('Overdue'),
                ],
              ),
              if (report.team != null) ...[
                const Divider(height: 18),
                Text(
                  report.status == 'In Progress'
                      ? '${report.team} · Due ${report.deadline}'
                      : report.team!,
                  style: metadataStyle,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class EvidenceImage extends StatefulWidget {
  final AdminService service;
  final String path;
  const EvidenceImage(this.service, this.path, {super.key});
  @override
  State<EvidenceImage> createState() => _EvidenceImageState();
}

class _EvidenceImageState extends State<EvidenceImage> {
  late Future<String> url;
  @override
  void initState() {
    super.initState();
    url = widget.service.signedImage(widget.path);
  }

  @override
  void didUpdateWidget(covariant EvidenceImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path)
      url = widget.service.signedImage(widget.path);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: url,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done)
        return const SizedBox(
          height: 140,
          child: Center(child: CircularProgressIndicator()),
        );
      if (!s.hasData)
        return TextButton(
          onPressed: () => setState(() {
            url = widget.service.signedImage(widget.path);
          }),
          child: const Text('Retry image'),
        );
      final link = s.data!;
      return InkWell(
        onTap: () => showDialog<void>(
          useRootNavigator: false,
          context: context,
          builder: (context) => Dialog.fullscreen(
            child: Scaffold(
              appBar: AppBar(
                title: const Text('Report evidence'),
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              body: Center(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Image.network(
                    link,
                    errorBuilder: (_, e, st) => const Text('Image unavailable'),
                  ),
                ),
              ),
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            link,
            height: 180,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (_, e, st) => TextButton(
              onPressed: () => setState(() {
                url = widget.service.signedImage(widget.path);
              }),
              child: const Text('Image unavailable — retry'),
            ),
          ),
        ),
      );
    },
  );
}

class ActivityList extends StatelessWidget {
  final List<Data> items;
  const ActivityList(this.items, {super.key});
  @override
  Widget build(BuildContext context) => items.isEmpty
      ? const Text('No activity yet.')
      : Column(
          children: items
              .map(
                (a) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history, color: Color(0xFF1565C0)),
                  title: Text(
                    a['activity_type']?.toString() ?? 'Activity',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    [
                      if (a['reports'] is Map)
                        (a['reports'] as Map)['reference'],
                      if (a['profiles'] is Map)
                        (a['profiles'] as Map)['full_name'],
                      displayDate(a['created_at']),
                      if (a['remarks'] != null &&
                          a['remarks'].toString().isNotEmpty)
                        a['remarks'],
                    ].where((v) => v != null).join('\n'),
                  ),
                ),
              )
              .toList(),
        );
}

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String message,
) async =>
    await showDialog<bool>(
      useRootNavigator: false,
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    ) ??
    false;

class ActionFooter extends StatelessWidget {
  const ActionFooter({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: AppTheme.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class StaleDataNotice extends StatelessWidget {
  const StaleDataNotice(this.retry, {super.key});
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.cloud_off_outlined),
    title: const Text('Showing previously loaded data'),
    trailing: TextButton(onPressed: retry, child: const Text('Retry')),
  );
}

class ReportProgress extends StatelessWidget {
  const ReportProgress(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) => Section(
    'Report progress',
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < statuses.length; i++)
          Expanded(
            child: Column(
              children: [
                Icon(
                  i <= statuses.indexOf(status)
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: i <= statuses.indexOf(status)
                      ? AppTheme.blue
                      : AppTheme.muted,
                ),
                const SizedBox(height: 6),
                Text(
                  statuses[i],
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
