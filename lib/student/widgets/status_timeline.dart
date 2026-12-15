import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/student_report.dart';
import '../models/timeline_entry.dart';

enum _StepState { done, current, upcoming }

int reachedStep(StudentReport report, List<TimelineEntry> entries) {
  if (report.isResolved) return trackingSteps.length - 1;
  var reached = report.status == 'In Progress' ? 2 : 0;
  for (final entry in entries) {
    if (entry.stepIndex > reached) reached = entry.stepIndex;
  }
  return reached;
}

class StatusTimeline extends StatelessWidget {
  final StudentReport report;
  final List<TimelineEntry> entries;
  final bool showUpcoming;

  const StatusTimeline({
    super.key,
    required this.report,
    required this.entries,
    this.showUpcoming = true,
  });

  static const List<String> _titles = [
    'Report Submitted',
    'Assigned',
    'In Progress',
    'Resolved',
  ];

  static const List<String> _defaultNotes = [
    'Your report has been received.',
    'A maintenance team has been assigned.',
    'The repair is in progress.',
    'The issue has been fixed.',
  ];

  DateTime? _firstAssignmentDate() {
    DateTime? first;

    for (final entry in entries) {
      if (entry.activityType == 'Maintenance Assigned' &&
          entry.newStatus == 'In Progress') {
        if (first == null || entry.createdAt.isBefore(first)) {
          first = entry.createdAt;
        }
      }
    }

    return first;
  }

  TimelineEntry? _latestFor(int step) {
    TimelineEntry? found;
    for (final entry in entries) {
      if (entry.stepIndex == step) found = entry;
    }
    return found;
  }

  @override
  Widget build(BuildContext context) {
    final current = reachedStep(report, entries);
    final count = showUpcoming ? trackingSteps.length : current + 1;

    return Column(
      children: [
        for (var i = 0; i < count; i++)
          _TimelineStep(
            title: _titles[i],
            entry: _latestFor(i),
            fallbackNote: i == 3 && report.completionRemarks != null
                ? report.completionRemarks!
                : _defaultNotes[i],
            fallbackDate: switch (i) {
              0 => report.createdAt,
              2 => report.status != 'Pending' ? _firstAssignmentDate() : null,
              3 => report.resolvedAt,
              _ => null,
            },
            state: i < current || report.isResolved
                ? _StepState.done
                : i == current
                ? _StepState.current
                : _StepState.upcoming,
            isLast: i == count - 1,
          ),
      ],
    );
  }
}

class _TimelineStep extends StatelessWidget {
  final String title;
  final TimelineEntry? entry;
  final String fallbackNote;
  final DateTime? fallbackDate;
  final _StepState state;
  final bool isLast;

  const _TimelineStep({
    required this.title,
    required this.entry,
    required this.fallbackNote,
    required this.fallbackDate,
    required this.state,
    required this.isLast,
  });

  Widget _icon(Color primary) {
    switch (state) {
      case _StepState.done:
        return const Icon(Icons.check_circle, color: Colors.green, size: 26);
      case _StepState.current:
        return Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: primary, width: 3),
          ),
          child: Center(
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: primary, shape: BoxShape.circle),
            ),
          ),
        );
      case _StepState.upcoming:
        return const Icon(Icons.radio_button_unchecked, size: 26);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final upcoming = state == _StepState.upcoming;
    final when = entry?.createdAt ?? fallbackDate;
    final date = when == null
        ? '-'
        : DateFormat('d MMM yyyy, h:mm a').format(when);
    final remarks = entry?.remarks?.trim() ?? '';
    final note = remarks.isNotEmpty ? remarks : fallbackNote;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                _icon(primary),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: state == _StepState.done
                          ? Colors.green
                          : Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: upcoming
                          ? Theme.of(context).colorScheme.onSurfaceVariant
                          : state == _StepState.current
                          ? primary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(date, style: const TextStyle(fontSize: 12)),
                  Text(
                    note,
                    style: TextStyle(
                      fontSize: 13,
                      color: upcoming
                          ? Theme.of(context).colorScheme.onSurfaceVariant
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
