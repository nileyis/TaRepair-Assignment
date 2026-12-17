import 'dart:math' as math;

import '../models/report.dart';

class TriageResult {
  const TriageResult(this.score, this.priority, this.reasons);
  final int score;
  final String priority;
  final List<String> reasons;
}

TriageResult assessReport(
  Data signals, {
  required DateTime now,
  required int confirmations,
  required bool overdue,
}) {
  var score = 0;
  final reasons = <String>[];
  void add(String label, int points) {
    if (points <= 0) return;
    score += points;
    reasons.add('$label (+$points)');
  }

  final safety = signals['is_safety_risk'] == true;
  if (safety) add('Reported safety risk', 40);
  if (signals['blocks_room_use'] == true) add('Room unusable', 20);
  if (signals['is_getting_worse'] == true) add('Getting worse', 15);
  add('Community confirmations', math.min(math.max(confirmations, 0) * 2, 15));
  final created = DateTime.tryParse('${signals['created_at']}');
  if (created != null) {
    final age = math.max(0, now.difference(created).inDays);
    add('Report age', math.min(age * 2, 10));
  }
  if (overdue) add('Past target date', 10);
  score = math.min(score, 100);
  final priority = safety || score >= 75
      ? 'Urgent'
      : score >= 50
      ? 'High'
      : score >= 25
      ? 'Medium'
      : 'Low';
  if (reasons.isEmpty) reasons.add('No escalation signals recorded');
  if (safety) reasons.add('Safety override: urgent review recommended');
  return TriageResult(score, priority, reasons);
}

int targetDays(String priority) => switch (priority) {
  'Urgent' => 0,
  'High' => 1,
  'Medium' => 3,
  _ => 7,
};

Data? recommendDepartment(String category, List<Data> teams) {
  final eligible = teams
      .where(
        (team) =>
            '${team['name']}'.trim().toLowerCase() ==
            category.trim().toLowerCase(),
      )
      .toList();
  if (eligible.isEmpty) return null;
  int workload(Data team) =>
      ((team['active_count'] as num?)?.toInt() ?? 0) +
      2 * ((team['overdue_count'] as num?)?.toInt() ?? 0);
  eligible.sort((a, b) {
    final order = workload(a).compareTo(workload(b));
    if (order != 0) return order;
    return '${a['id']}'.compareTo('${b['id']}');
  });
  return eligible.first;
}

class RecurringIssue {
  const RecurringIssue(this.location, this.category, this.count,
      {this.reports = const []});
  final String location;
  final String category;
  final int count;
  final List<Report> reports;
}

List<RecurringIssue> recurringIssues(Iterable<Report> reports) {
  final groups = <(String, String), List<Report>>{};
  final seen = <String>{};
  for (final report in reports) {
    if (!seen.add(report.id)) continue;
    final location = report.location.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    if (location.isEmpty) continue;
    final key = (location, report.category.trim().toLowerCase());
    groups.putIfAbsent(key, () => []).add(report);
  }
  final results = [
    for (final group in groups.values)
      if (group.length >= 2)
        RecurringIssue(
          group.first.location,
          group.first.category,
          group.length,
          reports: List<Report>.unmodifiable(group),
        ),
  ];
  results.sort((a, b) {
    final order = b.count.compareTo(a.count);
    if (order != 0) return order;
    return a.location.compareTo(b.location);
  });
  return results;
}

String aggregateCsv(Map<String, int> counts) {
  String escape(String value) {
    final safe = RegExp(r'^[\s]*[=+@\-]').hasMatch(value) ? "'$value" : value;
    return '"${safe.replaceAll('"', '""')}"';
  }

  return [
    'Category,Reports',
    for (final entry in counts.entries) '${escape(entry.key)},${entry.value}',
  ].join('\r\n');
}
