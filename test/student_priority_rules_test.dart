import 'package:flutter_test/flutter_test.dart';
import 'package:tarepair/student/services/priority_rules.dart';

void main() {
  PriorityResult run(
    String? category, {
    bool safety = false,
    bool blocks = false,
    bool worse = false,
  }) {
    return suggestPriority(
      category: category,
      isSafetyRisk: safety,
      blocksRoomUse: blocks,
      isGettingWorse: worse,
    );
  }

  test('category sets the starting level', () {
    expect(run('Electrical').level, 'High');
    expect(run('Plumbing').level, 'Medium');
    expect(run('Facilities').level, 'Low');
    expect(run('Cleaning').level, 'Low');
    expect(run('General Maintenance').level, 'Low');
  });

  test('no category gives Low', () {
    expect(run(null).level, 'Low');
  });

  test('safety risk jumps to High', () {
    expect(run('Facilities', safety: true).level, 'High');
  });

  test('blocks room use raises one level', () {
    expect(run('Facilities', blocks: true).level, 'Medium');
  });

  test('getting worse raises one level', () {
    expect(run('Plumbing', worse: true).level, 'High');
  });

  test('both questions raise two levels', () {
    expect(run('Facilities', blocks: true, worse: true).level, 'High');
  });

  test('never goes above High', () {
    expect(
      run('Electrical', safety: true, blocks: true, worse: true).level,
      'High',
    );
  });

  test('explanation lists the reasons', () {
    expect(
      run('Facilities', safety: true).explanation,
      'High because: Facilities issue, safety risk',
    );
  });
}
