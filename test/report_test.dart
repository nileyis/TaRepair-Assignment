import 'package:flutter_test/flutter_test.dart';
import 'package:tarepair/models/report.dart';

void main() {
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
