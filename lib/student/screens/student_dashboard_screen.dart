import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/student_report_provider.dart';
import '../widgets/report_card.dart';
import 'report_details_screen.dart';

class StudentDashboardScreen extends StatelessWidget {
  final VoidCallback onReportIssue;
  final VoidCallback onViewAll;

  const StudentDashboardScreen({
    super.key,
    required this.onReportIssue,
    required this.onViewAll,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentReportProvider>();
    final mine = provider.myReports;
    final pending = provider.countWithStatus('Pending');
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: provider.loadReports,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: primary.withValues(alpha: 0.12),
                    child: Icon(Icons.person, color: primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hello, ${provider.studentName}',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const Text(
                          'Welcome back',
                          style: TextStyle(color: Colors.black54, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (provider.offline)
                    const Tooltip(
                      message: 'Offline: showing saved reports',
                      child: Icon(Icons.cloud_off, color: Colors.orange),
                    ),
                ],
              ),
              if (provider.outbox.isNotEmpty) ...[
                const SizedBox(height: 12),
                const _UnsentBanner(),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [primary, primary.withValues(alpha: 0.7)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TARepair',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Report • Track • Maintain',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onReportIssue,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Report an Issue'),
              ),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.2,
                children: [
                  _StatTile(
                    icon: Icons.description_outlined,
                    color: primary,
                    label: 'My Reports',
                    value: mine.length,
                    onTap: onViewAll,
                  ),
                  _StatTile(
                    icon: Icons.autorenew,
                    color: Colors.blue,
                    label: 'In Progress',
                    value: provider.countWithStatus('In Progress'),
                    onTap: onViewAll,
                  ),
                  _StatTile(
                    icon: Icons.check_circle,
                    color: Colors.green,
                    label: 'Resolved',
                    value: provider.countWithStatus('Resolved'),
                    onTap: onViewAll,
                  ),
                  _StatTile(
                    icon: Icons.hourglass_bottom,
                    color: Colors.orange,
                    label: 'Pending',
                    value: pending,
                    onTap: onViewAll,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Recent Report',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onViewAll,
                    child: const Text('View All →'),
                  ),
                ],
              ),
              if (mine.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'No reports yet. Tap "Report an Issue" to start.',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),
                )
              else
                ReportCard(
                  report: mine.first,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ReportDetailsScreen(reportId: mine.first.id),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnsentBanner extends StatelessWidget {
  const _UnsentBanner();

  Future<void> _send(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final sent = await context.read<StudentReportProvider>().sendOutbox();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          sent == 0
              ? 'Still offline. Please try again when you are connected.'
              : 'Sent $sent saved report${sent == 1 ? '' : 's'}.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentReportProvider>();
    final count = provider.outbox.length;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off, color: Colors.orange),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You have $count unsent report${count == 1 ? '' : 's'} saved on this phone.',
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: ButtonStyle(
              minimumSize: WidgetStateProperty.all(const Size(0, 38)),
            ),
            onPressed: provider.sendingOutbox ? null : () => _send(context),
            child: Text(provider.sendingOutbox ? 'Sending...' : 'Send now'),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final int value;
  final VoidCallback onTap;

  const _StatTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                    Text(
                      '$value',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
