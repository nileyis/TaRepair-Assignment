import 'dart:async';
import 'dart:math';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/report.dart';

class ReportFilter {
  final String status, search, category, team, priority, sort;
  final bool overdue, urgent;
  final DateTime? from, to;
  const ReportFilter({this.status = 'All', this.search = '', this.category = 'All', this.team = 'All', this.priority = 'All', this.sort = 'Newest', this.overdue = false, this.urgent = false, this.from, this.to});
}

class AdminService {
  SupabaseClient get client => Supabase.instance.client;
  static const timeout = Duration(seconds: 25);
  static const pageSize = 20;
  Future<Data?> adminProfile() async {
    final user = client.auth.currentUser;
    if (user == null) return null;
    final p = await client.from('profiles').select().eq('id', user.id).maybeSingle().timeout(timeout);
    return p?['role'] == 'admin' ? p : null;
  }
  Future<Data> statistics() async {
    final result = await client.rpc('get_admin_dashboard_statistics').timeout(timeout);
    if (result == null) throw StateError('Administrator access required');
    return Map<String, dynamic>.from(result as Map);
  }
  Future<List<Data>> teams() async {
    final result = await client.rpc('get_maintenance_team_workload').timeout(timeout);
    return List<Data>.from(result as List);
  }
  Future<List<Report>> reports(ReportFilter f, {int page = 0}) async {
    var q = client.from('admin_report_list').select();
    if (f.status != 'All') q = q.eq('status', f.status);
    if (f.category != 'All') q = q.eq('category', f.category);
    if (f.team != 'All') q = q.eq('team_id', f.team);
    if (f.priority != 'All') q = q.eq('priority', f.priority);
    if (f.overdue) q = q.eq('overdue', true);
    if (f.urgent) q = q.eq('priority', 'Urgent').eq('status', 'In Progress');
    if (f.from != null) q = q.gte('created_at', dateOnly(f.from!) + 'T00:00:00+08:00');
    if (f.to != null) q = q.lt('created_at', dateOnly(f.to!.add(const Duration(days: 1))) + 'T00:00:00+08:00');
    final search = f.search.trim().replaceAll(RegExp(r'[,()"\\%_*]'), ' ').trim();
    if (search.isNotEmpty) {
      final pattern = '%$search%';
      q = q.or(['reference','title','location','category','reporter_name'].map((col) => col + '.ilike.' + pattern).join(','));
    }
    final ordered = switch (f.sort) {
      'Oldest' => q.order('created_at', ascending: true),
      'Priority' => q.order('priority_rank', ascending: false).order('created_at', ascending: false),
      'Deadline' => q.order('target_date', ascending: true, nullsFirst: false).order('created_at', ascending: false),
      _ => q.order('created_at', ascending: false),
    };
    final rows = await ordered.order('id', ascending: true).range(page * pageSize, (page + 1) * pageSize - 1).timeout(timeout);
    return rows.map(Report.new).toList();
  }
  Future<Report> report(String id) async => Report(await client.from('admin_report_list').select().eq('id', id).single().timeout(timeout));
  Future<List<Data>> activity({String? reportId}) async {
    var q = client.from('report_activity').select('*, profiles(full_name), reports(reference)');
    if (reportId != null) q = q.eq('report_id', reportId);
    return await q.order('created_at', ascending: reportId != null).limit(reportId == null ? 8 : 500).timeout(timeout);
  }
  Future<void> assign(Report r, String team, String priority, DateTime date, String remarks, String reason) async {
    await client.rpc('assign_maintenance', params: {'p_report':r.id,'p_team':team,'p_priority':priority,'p_date':dateOnly(date),'p_remarks':remarks,'p_expected':r.version,'p_reason':reason}).timeout(timeout);
  }
  Future<String> signedImage(String path) => client.storage.from('tarepair-media').createSignedUrl(path, 600).timeout(timeout);
  Future<void> update(Report r, bool resolve, String remarks, XFile? image) async {
    String? path;
    if (resolve && image != null) {
      final bytes = await image.readAsBytes();
      final extension = image.name.split('.').last.toLowerCase();
      final mime = switch (extension) {'jpg' || 'jpeg' => 'image/jpeg', 'png' => 'image/png', 'webp' => 'image/webp', _ => null};
      if (mime == null || bytes.isEmpty || bytes.length > 5 * 1024 * 1024) throw StateError('Select a JPEG, PNG or WebP image up to 5 MiB.');
      final user = client.auth.currentUser;
      if (user == null) throw StateError('Session expired');
      final token = List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      path = 'v2/completion/' + user.id + '/' + r.id + '/' + token + '.' + extension;
      await client.storage.from('tarepair-media').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false)).timeout(timeout);
    }
    try {
      await client.rpc('update_report_status', params: {'p_report':r.id,'p_resolve':resolve,'p_remarks':remarks,'p_image':path,'p_expected':r.version}).timeout(timeout);
    } on PostgrestException {
      if (path != null) {
        try { await client.storage.from('tarepair-media').remove([path]).timeout(timeout); } catch (_) { }
      }
      rethrow;
    }
  }
}
