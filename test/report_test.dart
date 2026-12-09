import 'package:flutter_test/flutter_test.dart';
import 'package:tarepair/models/report.dart';

void main() {
  completionMetricTests();
  test('Report statuses remain limited to the required lifecycle', () {
    expect(statuses, ['Pending', 'In Progress', 'Resolved']);
  });
  test('Deadline and overdue values are derived from backend fields', () {
    final r = Report({
      'status': 'In Progress',
      'target_date': '2026-01-01',
      'overdue': true,
    });
    expect(r.overdue, isTrue);
    expect(r.deadline, '2026-01-01');
  });
  test('Campus date formatting uses MYT', () {
    expect(displayDate('2026-12-09T17:00:00Z'), '2026-12-10 · 01:00 MYT');
  });
}

void completionMetricTests() {
  test('Resolution duration and campus deadline are calculated correctly', () {
    final report = Report({
      'created_at': '2026-12-09T15:00:00Z',
      'resolved_at': '2026-12-09T16:30:00Z',
      'target_date': '2026-12-09',
    });
    expect(report.resolutionMinutes, 90);
    expect(report.completedOnTime, isFalse);
    expect(formatDuration(90), '1h 30m');
    expect(formatDuration(15), '15 min');
  });
}
