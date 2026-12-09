import 'dart:convert';

import '../services/priority_rules.dart';

class ReportDraft {
  static const String formKind = 'form';
  static const String outboxKind = 'outbox';

  final int? id;
  final String kind;
  final String? category;
  final String? place;
  final String room;
  final String title;
  final String description;
  final double? latitude;
  final double? longitude;
  final bool isSafetyRisk;
  final bool blocksRoomUse;
  final bool isGettingWorse;
  final String? photoPath;
  final DateTime updatedAt;

  const ReportDraft({
    this.id,
    this.kind = formKind,
    this.category,
    this.place,
    this.room = '',
    this.title = '',
    this.description = '',
    this.latitude,
    this.longitude,
    this.isSafetyRisk = false,
    this.blocksRoomUse = false,
    this.isGettingWorse = false,
    this.photoPath,
    required this.updatedAt,
  });

  bool get isEmpty =>
      category == null &&
      place == null &&
      room.trim().isEmpty &&
      title.trim().isEmpty &&
      description.trim().isEmpty &&
      photoPath == null &&
      latitude == null &&
      !isSafetyRisk &&
      !blocksRoomUse &&
      !isGettingWorse;

  String get location => '${place ?? 'Other'}, ${room.trim()}';

  String get suggestedPriority => suggestPriority(
    category: category,
    isSafetyRisk: isSafetyRisk,
    blocksRoomUse: blocksRoomUse,
    isGettingWorse: isGettingWorse,
  ).level;

  ReportDraft asOutbox() => ReportDraft(
    kind: outboxKind,
    category: category,
    place: place,
    room: room,
    title: title,
    description: description,
    latitude: latitude,
    longitude: longitude,
    isSafetyRisk: isSafetyRisk,
    blocksRoomUse: blocksRoomUse,
    isGettingWorse: isGettingWorse,
    photoPath: photoPath,
    updatedAt: DateTime.now(),
  );

  Map<String, dynamic> toInsertMap(String reporterId, String? imagePath) {
    return {
      'reporter_id': reporterId,
      'title': title.trim(),
      'description': description.trim(),
      'location': location,
      'category': category,
      'image_path': imagePath,
      'is_safety_risk': isSafetyRisk,
      'blocks_room_use': blocksRoomUse,
      'is_getting_worse': isGettingWorse,
      'suggested_priority': suggestedPriority,
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  Map<String, Object?> toMap() {
    return {
      'kind': kind,
      'category': category,
      'place': place,
      'room': room,
      'title': title,
      'description': description,
      'latitude': latitude,
      'longitude': longitude,
      'is_safety_risk': isSafetyRisk ? 1 : 0,
      'blocks_room_use': blocksRoomUse ? 1 : 0,
      'is_getting_worse': isGettingWorse ? 1 : 0,
      'photo_paths': jsonEncode([?photoPath]),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory ReportDraft.fromMap(Map<String, Object?> map) {
    final photos = List<String>.from(
      jsonDecode(map['photo_paths'] as String? ?? '[]') as List,
    );
    return ReportDraft(
      id: map['id'] as int?,
      kind: map['kind'] as String? ?? formKind,
      category: map['category'] as String?,
      place: map['place'] as String?,
      room: map['room'] as String? ?? '',
      title: map['title'] as String? ?? '',
      description: map['description'] as String? ?? '',
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      isSafetyRisk: map['is_safety_risk'] == 1,
      blocksRoomUse: map['blocks_room_use'] == 1,
      isGettingWorse: map['is_getting_worse'] == 1,
      photoPath: photos.isEmpty ? null : photos.first,
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}
