import 'dart:async';
import 'dart:math';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/report.dart';

class ReportFilter {
  final String status, search, category, team, priority, sort;
  final bool overdue, urgent;
  final DateTime? from, to;
  const ReportFilter({
    this.status = 'All',
    this.search = '',
    this.category = 'All',
    this.team = 'All',
    this.priority = 'All',
    this.sort = 'Newest',
    this.overdue = false,
    this.urgent = false,
    this.from,
    this.to,
  });
}

class AdminService {
  late final StreamController<void> _changes = StreamController.broadcast(
    onListen: _subscribe,
    onCancel: _unsubscribe,
  );
  RealtimeChannel? _reportChannel;
  Timer? _notification;
  int _channelSequence = 0;

  Stream<void> get reportChanges => _changes.stream;

  void _subscribe() {
    _reportChannel = client
        .channel('admin-reports-${++_channelSequence}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'reports',
          callback: (_) => _scheduleRefresh(),
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) _scheduleRefresh();
        });
  }

  void _scheduleRefresh() {
    _notification?.cancel();
    _notification = Timer(const Duration(milliseconds: 300), () {
      if (_changes.hasListener) _changes.add(null);
    });
  }

  void _unsubscribe() {
    _notification?.cancel();
    final channel = _reportChannel;
    _reportChannel = null;
    if (channel != null)
      unawaited(
        client
            .removeChannel(channel)
            .then<void>((_) {}, onError: (Object _) {}),
      );
  }

  SupabaseClient get client => Supabase.instance.client;

  String? get currentAccountId => client.auth.currentUser?.id;

  Stream<String?> get accountChanges =>
      client.auth.onAuthStateChange.map((event) => event.session?.user.id);
  static const timeout = Duration(seconds: 25);
  static const pageSize = 20;
  Future<Data?> adminProfile() async {
    final user = client.auth.currentUser;
    if (user == null) return null;
    final p = await client
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle()
        .timeout(timeout);
    return p?['role'] == 'admin' ? p : null;
  }

  Future<Data> statistics() async {
    final result = await client
        .rpc('get_admin_dashboard_statistics')
        .timeout(timeout);
    if (result == null) throw StateError('Administrator access required');
    return Map<String, dynamic>.from(result as Map);
  }

  Future<List<Data>> teams() async {
    final result = await client
        .rpc('get_maintenance_team_workload')
        .timeout(timeout);
    return List<Data>.from(result as List);
  }

  Future<List<Report>> reports(
    ReportFilter f, {
    int page = 0,
    int pages = 1,
  }) async {
    var q = client.from('admin_report_list').select();
    if (f.status != 'All') q = q.eq('status', f.status);
    if (f.category != 'All') q = q.eq('category', f.category);
    if (f.team != 'All') q = q.eq('team_id', f.team);
    if (f.priority != 'All') q = q.eq('priority', f.priority);
    if (f.overdue) q = q.eq('overdue', true);
    if (f.urgent) q = q.eq('priority', 'Urgent').eq('status', 'In Progress');
    if (f.from != null)
      q = q.gte('created_at', dateOnly(f.from!) + 'T00:00:00+08:00');
    final lastDay = f.to;
    if (lastDay != null) {
      final nextDay = DateTime.utc(
        lastDay.year,
        lastDay.month,
        lastDay.day + 1,
      );
      q = q.lt('created_at', '${dateOnly(nextDay)}T00:00:00+08:00');
    }
    final search = f.search
        .trim()
        .replaceAll(RegExp(r'[,()"\\%_*]'), ' ')
        .trim();
    if (search.isNotEmpty) {
      final pattern = '%$search%';
      q = q.or(
        [
          'reference',
          'title',
          'location',
          'category',
          'reporter_name',
        ].map((col) => col + '.ilike.' + pattern).join(','),
      );
    }
    final ordered = switch (f.sort) {
      'Oldest' => q.order('created_at', ascending: true),
      'Priority' =>
        q
            .order('priority_rank', ascending: false)
            .order('created_at', ascending: false),
      'Deadline' =>
        q
            .order('target_date', ascending: true, nullsFirst: false)
            .order('created_at', ascending: false),
      _ => q.order('created_at', ascending: false),
    };
    final reports = <Report>[];
    final sorted = ordered.order('id', ascending: true);
    const batchSize = 20 * pageSize;
    final end = (page + pages) * pageSize;
    for (var start = page * pageSize; start < end; start += batchSize) {
      final size = min(batchSize, end - start);
      final rows = await sorted.range(start, start + size - 1).timeout(timeout);
      reports.addAll(rows.map(Report.new));
      if (rows.length < size) break;
    }
    return reports;
  }

  Future<Report> report(String id) async => Report(
    await client
        .from('admin_report_list')
        .select()
        .eq('id', id)
        .single()
        .timeout(timeout),
  );
  Future<List<Data>> activity({String? reportId}) async {
    var q = client
        .from('report_activity')
        .select('*, profiles(full_name), reports(reference)');
    if (reportId != null) q = q.eq('report_id', reportId);
    final ordered = q
        .order('created_at', ascending: reportId != null)
        .order('id');
    if (reportId == null) return ordered.limit(8).timeout(timeout);
    const batchSize = 200;
    final history = <Data>[];
    while (true) {
      final batch = await ordered
          .range(history.length, history.length + batchSize - 1)
          .timeout(timeout);
      history.addAll(batch);
      if (batch.length < batchSize) return history;
    }
  }

  Future<void> assign(
    Report r,
    String team,
    String priority,
    DateTime date,
    String remarks,
    String reason,
  ) async {
    await client
        .rpc(
          'assign_maintenance',
          params: {
            'p_report': r.id,
            'p_team': team,
            'p_priority': priority,
            'p_date': dateOnly(date),
            'p_remarks': remarks,
            'p_expected': r.version,
            'p_reason': reason,
          },
        )
        .timeout(timeout);
  }

  Future<void> linkAndAssign(
    List<Report> reports,
    String team,
    String priority,
    DateTime date,
  ) async {
    await client.rpc('link_and_assign_reports', params: {
      'p_versions': {for (final r in reports) r.id: r.version},
      'p_team': team,
      'p_priority': priority,
      'p_date': dateOnly(date),
    }).timeout(timeout);
  }

  Future<List<Report>> linkedReports(String id) async {
    final result = await client.rpc('linked_report_ids', params: {
      'p_report': id,
    }).timeout(timeout);
    final ids = List<String>.from(result as List);
    return Future.wait(ids.map(report));
  }

  Future<String> signedImage(String path) => client.storage
      .from('tarepair-media')
      .createSignedUrl(path, 600)
      .timeout(timeout);
  Future<void> update(
    Report r,
    bool resolve,
    String remarks,
    XFile? image, {
    List<Report> linked = const [],
  }) async {
    final account = currentAccountId;
    if (account == null) throw StateError('Session expired');
    String? path;
    if (resolve && image != null) {
      final bytes = await image.readAsBytes();
      final extension = image.name.split('.').last.toLowerCase();
      final mime = switch (extension) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => null,
      };
      if (mime == null || bytes.isEmpty || bytes.length > 5 * 1024 * 1024)
        throw StateError('Select a JPEG, PNG or WebP image up to 5 MiB.');
      final user = client.auth.currentUser;
      if (user == null) throw StateError('Session expired');
      final token = List.generate(
        16,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      path =
          'v2/completion/' +
          user.id +
          '/' +
          r.id +
          '/' +
          token +
          '.' +
          extension;
      await client.storage
          .from('tarepair-media')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          )
          .timeout(timeout);
    }
    try {
      if (currentAccountId != account) throw StateError('Session changed');
      if (linked.isNotEmpty) {
        await client.rpc('update_linked_reports', params: {
          'p_report': r.id,
          'p_resolve': resolve,
          'p_remarks': remarks,
          'p_image': path,
          'p_versions': {for (final item in linked) item.id: item.version},
        }).timeout(timeout);
      } else {
        await client
            .rpc(
              'update_report_status',
              params: {
                'p_report': r.id,
                'p_resolve': resolve,
                'p_remarks': remarks,
                'p_image': path,
                'p_expected': r.version,
              },
            )
            .timeout(timeout);
      }
    } on PostgrestException {
      if (path != null) {
        try {
          await client.storage
              .from('tarepair-media')
              .remove([path])
              .timeout(timeout);
        } catch (_) {}
      }
      rethrow;
    }
  }
}
