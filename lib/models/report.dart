typedef Data = Map<String, dynamic>;

const statuses = ['Pending', 'In Progress', 'Resolved'];
const categories = [
  'Electrical',
  'Plumbing',
  'Facilities',
  'Cleaning',
  'General Maintenance',
];
const priorities = ['Low', 'Medium', 'High', 'Urgent'];

DateTime campusNow() => DateTime.now().toUtc().add(const Duration(hours: 8));
String dateOnly(DateTime date) => date.toIso8601String().substring(0, 10);
String displayDate(Object? raw) {
  if (raw == null) return 'Not set';
  final parsed = DateTime.tryParse(raw.toString());
  if (parsed == null) return raw.toString();
  if (raw.toString().length == 10) return dateOnly(parsed);
  final local = parsed.toUtc().add(const Duration(hours: 8));
  return dateOnly(local) +
      ' · ' +
      local.toIso8601String().substring(11, 16) +
      ' MYT';
}

class Report {
  final Data data;
  const Report(this.data);
  String get id => data['id'] as String;
  String get reference => data['reference'] as String;
  String get title => data['title'] as String;
  String get status => data['status'] as String;
  String get category => data['category'] as String;
  String get location => data['location'] as String;
  String get version => data['updated_at'] as String;
  String? get priority => data['priority'] as String?;
  String? get team => data['team_name'] as String?;
  String? get teamId => data['team_id'] as String?;
  bool get overdue => data['overdue'] == true;
  int? get daysUntilDeadline {
    if (status != 'In Progress') return null;
    final date = data['target_date'];
    if (date == null) return null;
    final due = DateTime.tryParse('${date}T00:00:00Z');
    final now = campusNow();
    return due?.difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }

  bool get dueSoon {
    final remaining = daysUntilDeadline;
    return remaining != null && remaining >= 0 && remaining <= 3;
  }

  String get deadline => displayDate(data['target_date']);
}

String formatDuration(int minutes) {
  if (minutes < 60) return '$minutes min';
  if (minutes < 1440) return '${minutes ~/ 60}h ${minutes % 60}m';
  return '${minutes ~/ 1440}d ${(minutes % 1440) ~/ 60}h';
}

extension ReportCompletion on Report {
  int? get resolutionMinutes {
    final start = DateTime.tryParse(data['created_at'].toString());
    final end = DateTime.tryParse(data['resolved_at'].toString());
    if (start == null || end == null || end.isBefore(start)) return null;
    return end.difference(start).inMinutes;
  }

  bool? get completedOnTime {
    final end = DateTime.tryParse(data['resolved_at'].toString());
    final due = data['target_date']?.toString();
    if (end == null || due == null) return null;
    return dateOnly(end.toUtc().add(const Duration(hours: 8))).compareTo(due) <=
        0;
  }
}
