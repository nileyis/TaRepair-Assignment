const List<String> priorityLevels = ['Low', 'Medium', 'High'];

const List<String> reportCategories = [
  'Electrical',
  'Plumbing',
  'Facilities',
  'Cleaning',
  'General Maintenance',
];

class PriorityResult {
  final String level;
  final List<String> reasons;

  const PriorityResult(this.level, this.reasons);

  String get explanation =>
      reasons.isEmpty ? level : '$level because: ${reasons.join(', ')}';
}

String basePriorityForCategory(String category) {
  switch (category) {
    case 'Electrical':
      return 'High';
    case 'Plumbing':
      return 'Medium';
    default:
      return 'Low';
  }
}

PriorityResult suggestPriority({
  required String? category,
  required bool isSafetyRisk,
  required bool blocksRoomUse,
  required bool isGettingWorse,
}) {
  if (category == null) {
    return const PriorityResult('Low', []);
  }

  var index = priorityLevels.indexOf(basePriorityForCategory(category));
  final reasons = <String>['$category issue'];

  if (isSafetyRisk) {
    index = priorityLevels.length - 1;
    reasons.add('safety risk');
  }
  if (blocksRoomUse) {
    index++;
    reasons.add('room cannot be used');
  }
  if (isGettingWorse) {
    index++;
    reasons.add('getting worse');
  }

  if (index > priorityLevels.length - 1) {
    index = priorityLevels.length - 1;
  }

  return PriorityResult(priorityLevels[index], reasons);
}
