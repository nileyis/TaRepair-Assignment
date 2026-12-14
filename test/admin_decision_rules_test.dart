import 'package:flutter_test/flutter_test.dart';
import 'package:tarepair/models/report.dart';
import 'package:tarepair/services/admin_decision_rules.dart';

void main() {
  final now = DateTime.utc(2026, 12, 14);

  test('reported safety hazard triggers urgent review', () {
    final result = assessReport(
      {'is_safety_risk': true, 'created_at': now.toIso8601String()},
      now: now,
      confirmations: 0,
      overdue: false,
    );
    expect(result.score, 40);
    expect(result.priority, 'Urgent');
    expect(result.reasons.last, contains('Safety override'));
  });

  test('score is bounded despite age and confirmation extremes', () {
    final result = assessReport(
      {
        'is_safety_risk': true,
        'blocks_room_use': true,
        'is_getting_worse': true,
        'created_at': '2020-01-01T00:00:00Z',
      },
      now: now,
      confirmations: 10000,
      overdue: true,
    );
    expect(result.score, 100);
    expect(result.priority, 'Urgent');
  });

  test('future dates and negative confirmations do not add points', () {
    final result = assessReport(
      {'created_at': '2027-01-01T00:00:00Z'},
      now: now,
      confirmations: -4,
      overdue: false,
    );
    expect(result.score, 0);
    expect(result.priority, 'Low');
  });

  test('non-safety reports use weighted thresholds', () {
    final result = assessReport(
      {'blocks_room_use': true, 'is_getting_worse': true},
      now: now,
      confirmations: 8,
      overdue: false,
    );
    expect(result.score, 50);
    expect(result.priority, 'High');
    expect(targetDays(result.priority), 1);
  });

  test('department expertise takes precedence over workload', () {
    final result = recommendDepartment('Electrical', [
      {'id': '1', 'name': 'Cleaning', 'active_count': 0},
      {
        'id': '2',
        'name': 'Electrical',
        'active_count': 3,
        'overdue_count': 2,
      },
      {
        'id': '3',
        'name': ' electrical ',
        'active_count': 5,
        'overdue_count': 0,
      },
    ]);
    expect(result?['id'], '3');
    expect(recommendDepartment('Plumbing', []), isNull);
  });

  test('recurrence grouping normalizes labels and unique identifiers', () {
    const rows = [
      Report({'id': '1', 'location': 'Block A', 'category': 'Electrical'}),
      Report({'id': '2', 'location': 'block  a', 'category': 'electrical'}),
      Report({'id': '2', 'location': 'block  a', 'category': 'electrical'}),
      Report({'id': '3', 'location': 'Block A', 'category': 'Cleaning'}),
    ];
    final results = recurringIssues(rows);
    expect(results, hasLength(1));
    expect(results.single.count, 2);
  });

  test('CSV quotes labels and neutralizes spreadsheet formulas', () {
    final csv = aggregateCsv({'Electrical': 2, '=1+1': 3, 'a"b': 1});
    expect(csv, contains('"Electrical",2'));
    expect(csv, contains('"\'=1+1",3'));
    expect(csv, contains('"a""b",1'));
  });
}
