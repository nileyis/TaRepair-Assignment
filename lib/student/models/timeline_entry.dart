class TimelineEntry {
  final String activityType;
  final String description;
  final String? remarks;
  final String? newStatus;
  final DateTime createdAt;

  const TimelineEntry({
    required this.activityType,
    required this.description,
    this.remarks,
    this.newStatus,
    required this.createdAt,
  });

  factory TimelineEntry.fromMap(Map<String, dynamic> map) {
    return TimelineEntry(
      activityType: map['activity_type'] as String? ?? '',
      description: map['description'] as String? ?? '',
      remarks: map['remarks'] as String?,
      newStatus: map['new_status'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
    );
  }

  int get stepIndex {
    switch (activityType) {
      case 'Report Submitted':
        return 0;
      case 'Maintenance Assigned':
      case 'Maintenance Reassigned':
        return 1;
      case 'Progress Updated':
        return 2;
      case 'Report Resolved':
        return 3;
      default:
        return -1;
    }
  }
}
