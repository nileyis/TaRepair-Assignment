import 'dart:async';
import 'dart:math';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/report_draft.dart';
import '../models/student_report.dart';
import '../models/timeline_entry.dart';

class StudentReportService {
  static const bucket = 'tarepair-media';
  static const maxPhotoBytes = 5 * 1024 * 1024;
  static const timeout = Duration(seconds: 25);
  static const _reportColumns =
      'id,reference,title,description,location,category,image_path,status,'
      'latitude,longitude,completion_remarks,created_at,updated_at,resolved_at';

  SupabaseClient get client => Supabase.instance.client;

  String? get userId => client.auth.currentUser?.id;

  String _requireUser() {
    final id = userId;
    if (id == null) throw StateError('Please sign in again.');
    return id;
  }

  Future<Map<String, dynamic>?> myProfile() async {
    final id = userId;
    if (id == null) return null;
    return client
        .from('profiles')
        .select('id,full_name,role,student_id')
        .eq('id', id)
        .maybeSingle()
        .timeout(timeout);
  }

  Future<List<StudentReport>> fetchMyReports() async {
    final id = _requireUser();
    final rows = await client
        .from('reports')
        .select(_reportColumns)
        .eq('reporter_id', id)
        .order('created_at', ascending: false)
        .timeout(timeout);
    return rows.map(StudentReport.fromMap).toList();
  }

  Future<List<StudentReport>> fetchCommunityReports() async {
    final rows = await client.rpc('get_community_reports').timeout(timeout);
    return (rows as List)
        .map((row) => StudentReport.fromMap(row as Map<String, dynamic>))
        .toList();
  }

  Future<int> confirmReport(String reportId) async {
    final count = await client
        .rpc('confirm_report', params: {'target_report': reportId})
        .timeout(timeout);
    return (count as num).toInt();
  }

  Future<List<TimelineEntry>> fetchTimeline(String reportId) async {
    final rows = await client
        .from('report_activity')
        .select('activity_type,description,remarks,new_status,created_at')
        .eq('report_id', reportId)
        .order('created_at')
        .timeout(timeout);
    return rows.map(TimelineEntry.fromMap).toList();
  }

  Future<String> signedImage(String path) =>
      client.storage.from(bucket).createSignedUrl(path, 600).timeout(timeout);

  Future<String> _uploadPhoto(String uid, String localPath) async {
    final file = XFile(localPath);
    final bytes = await file.readAsBytes();
    final extension = localPath.split('.').last.toLowerCase();
    final mime = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => null,
    };
    if (mime == null || bytes.isEmpty || bytes.length > maxPhotoBytes) {
      throw StateError('Please use a JPEG, PNG or WebP photo up to 5 MB.');
    }
    final token = List.generate(
      16,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final path = 'v2/reports/$uid/$token.$extension';
    await client.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mime, upsert: false),
        )
        .timeout(timeout);
    return path;
  }

  Future<StudentReport> submit(ReportDraft draft) async {
    final uid = _requireUser();
    String? imagePath;
    if (draft.photoPath != null) {
      imagePath = await _uploadPhoto(uid, draft.photoPath!);
    }
    try {
      final row = await client
          .from('reports')
          .insert(draft.toInsertMap(uid, imagePath))
          .select(_reportColumns)
          .single()
          .timeout(timeout);
      return StudentReport.fromMap(row);
    } on PostgrestException {
      if (imagePath != null) {
        try {
          await client.storage.from(bucket).remove([imagePath]);
        } catch (_) {}
      }
      rethrow;
    }
  }

  RealtimeChannel watchMyReports(void Function() onChange) {
    final uid = _requireUser();
    return client
        .channel(
          'student-reports-$uid-${DateTime.now().millisecondsSinceEpoch}',
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'reports',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'reporter_id',
            value: uid,
          ),
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  Future<void> stopWatching(RealtimeChannel channel) async {
    try {
      await client.removeChannel(channel);
    } catch (_) {}
  }
}
