const List<String> trackingSteps = [
  'Pending',
  'Assigned',
  'In Progress',
  'Resolved',
];

class StudentReport {
  final String id;
  final String reference;
  final String title;
  final String description;
  final String category;
  final String location;
  final String status;
  final String? imagePath;
  final double? latitude;
  final double? longitude;
  final bool isMine;
  final int confirmations;
  final bool confirmedByMe;
  final String? completionRemarks;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? resolvedAt;

  const StudentReport({
    required this.id,
    required this.reference,
    required this.title,
    required this.description,
    required this.category,
    required this.location,
    required this.status,
    this.imagePath,
    this.latitude,
    this.longitude,
    this.isMine = true,
    this.confirmations = 0,
    this.confirmedByMe = false,
    this.completionRemarks,
    this.createdAt,
    this.updatedAt,
    this.resolvedAt,
  });

  factory StudentReport.fromMap(Map<String, dynamic> map) {
    return StudentReport(
      id: map['id'] as String,
      reference: map['reference'] as String? ?? '',
      title: map['title'] as String? ?? '',
      description: map['description'] as String? ?? '',
      category: map['category'] as String? ?? 'General Maintenance',
      location: map['location'] as String? ?? '',
      status: map['status'] as String? ?? 'Pending',
      imagePath: map['image_path'] as String?,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      isMine: map['is_mine'] as bool? ?? true,
      confirmations: (map['confirmations'] as num?)?.toInt() ?? 0,
      confirmedByMe: map['confirmed_by_me'] as bool? ?? false,
      completionRemarks: map['completion_remarks'] as String?,
      createdAt: _readDate(map['created_at']),
      updatedAt: _readDate(map['updated_at']),
      resolvedAt: _readDate(map['resolved_at']),
    );
  }

  Map<String, dynamic> toCacheMap() {
    return {
      'id': id,
      'reference': reference,
      'title': title,
      'description': description,
      'category': category,
      'location': location,
      'status': status,
      'image_path': imagePath,
      'latitude': latitude,
      'longitude': longitude,
      'is_mine': isMine,
      'confirmations': confirmations,
      'confirmed_by_me': confirmedByMe,
      'completion_remarks': completionRemarks,
      'created_at': createdAt?.toUtc().toIso8601String(),
      'updated_at': updatedAt?.toUtc().toIso8601String(),
      'resolved_at': resolvedAt?.toUtc().toIso8601String(),
    };
  }

  StudentReport copyWith({int? confirmations, bool? confirmedByMe}) {
    return StudentReport(
      id: id,
      reference: reference,
      title: title,
      description: description,
      category: category,
      location: location,
      status: status,
      imagePath: imagePath,
      latitude: latitude,
      longitude: longitude,
      isMine: isMine,
      confirmations: confirmations ?? this.confirmations,
      confirmedByMe: confirmedByMe ?? this.confirmedByMe,
      completionRemarks: completionRemarks,
      createdAt: createdAt,
      updatedAt: updatedAt,
      resolvedAt: resolvedAt,
    );
  }

  bool get isResolved => status == 'Resolved';

  bool get hasLocation => latitude != null && longitude != null;

  static DateTime? _readDate(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}
