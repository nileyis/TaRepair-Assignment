import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/student_report.dart';
import 'report_photo.dart';
import 'status_badge.dart';

IconData categoryIcon(String category) {
  switch (category) {
    case 'Electrical':
      return Icons.bolt;
    case 'Plumbing':
      return Icons.water_drop;
    case 'Facilities':
      return Icons.chair;
    case 'Cleaning':
      return Icons.cleaning_services;
    default:
      return Icons.build;
  }
}

class ReportCard extends StatelessWidget {
  final StudentReport report;
  final VoidCallback? onTap;
  final bool showMeToo;
  final VoidCallback? onMeToo;

  const ReportCard({
    super.key,
    required this.report,
    this.onTap,
    this.showMeToo = false,
    this.onMeToo,
  });

  Widget _buildMeToo() {
    final count = '${report.confirmations}';
    if (report.isMine || onMeToo == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              report.confirmedByMe ? Icons.thumb_up : Icons.thumb_up_outlined,
              size: 15,
              color: Colors.black45,
            ),
            const SizedBox(width: 4),
            Text(
              report.isMine
                  ? '$count · Your report'
                  : report.confirmedByMe
                  ? '$count · You said Me too'
                  : count,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: SizedBox(
        height: 30,
        child: OutlinedButton.icon(
          onPressed: onMeToo,
          style: ButtonStyle(
            minimumSize: WidgetStateProperty.all(const Size(0, 30)),
            padding: WidgetStateProperty.all(
              const EdgeInsets.symmetric(horizontal: 10),
            ),
            visualDensity: VisualDensity.compact,
          ),
          icon: const Icon(Icons.thumb_up_outlined, size: 16),
          label: Text('Me too · $count'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final date = report.createdAt == null
        ? ''
        : DateFormat('d MMM yyyy').format(report.createdAt!);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _Thumbnail(report: report),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      report.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      date,
                      style: const TextStyle(
                        color: Colors.black45,
                        fontSize: 12,
                      ),
                    ),
                    if (showMeToo) _buildMeToo(),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(report.status),
              if (onTap != null)
                const Icon(Icons.chevron_right, color: Colors.black38),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  final StudentReport report;

  const _Thumbnail({required this.report});

  @override
  Widget build(BuildContext context) {
    if (report.imagePath != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ReportPhoto(report.imagePath!, width: 56, height: 56),
      );
    }
    final color = Theme.of(context).colorScheme.primary;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(categoryIcon(report.category), color: color),
    );
  }
}
