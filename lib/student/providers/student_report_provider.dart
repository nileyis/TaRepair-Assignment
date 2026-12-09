import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/report_draft.dart';
import '../models/student_report.dart';
import '../models/timeline_entry.dart';
import '../services/report_local_db.dart';
import '../services/student_report_service.dart';

class StudentReportProvider extends ChangeNotifier {
  final StudentReportService service;
  final ReportLocalDb localDb;

  StudentReportProvider({StudentReportService? service, ReportLocalDb? localDb})
    : service = service ?? StudentReportService(),
      localDb = localDb ?? ReportLocalDb.instance;

  List<StudentReport> _mine = [];
  List<StudentReport> _community = [];
  List<ReportDraft> _outbox = [];
  String _studentName = 'Student';
  bool _loading = false;
  bool _offline = false;
  bool _sendingOutbox = false;
  RealtimeChannel? _channel;
  Timer? _refreshTimer;

  List<StudentReport> get myReports => List.unmodifiable(_mine);
  List<StudentReport> get communityReports => List.unmodifiable(_community);
  List<ReportDraft> get outbox => List.unmodifiable(_outbox);
  String get studentName => _studentName;
  bool get loading => _loading;
  bool get offline => _offline;
  bool get sendingOutbox => _sendingOutbox;

  static Future<bool> isOnline() async {
    final results = await Connectivity().checkConnectivity();
    return results.any((r) => r != ConnectivityResult.none);
  }

  Future<void> start() async {
    await Future.wait([loadOutbox(), loadReports(), _loadProfile()]);
    _channel ??= service.watchMyReports(_scheduleRefresh);
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 300), loadReports);
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await service.myProfile();
      final name = profile?['full_name'] as String?;
      if (name != null && name.trim().isNotEmpty) {
        _studentName = name;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> loadReports() async {
    final uid = service.userId;
    if (uid == null) return;
    _loading = true;
    notifyListeners();
    try {
      final results = await Future.wait([
        service.fetchMyReports(),
        service.fetchCommunityReports(),
      ]);
      _community = results[1];
      final counts = {for (final r in _community) r.id: r.confirmations};
      _mine = results[0]
          .map((r) => r.copyWith(confirmations: counts[r.id] ?? 0))
          .toList();
      _offline = false;
      await localDb.cacheReports(uid, _mine);
    } catch (_) {
      _offline = true;
      if (_mine.isEmpty) _mine = await localDb.getCachedReports(uid);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  StudentReport? findMine(String id) {
    for (final report in _mine) {
      if (report.id == id) return report;
    }
    return null;
  }

  int countWithStatus(String status) =>
      _mine.where((r) => r.status == status).length;

  bool canConfirm(StudentReport report) =>
      !report.isMine && !report.isResolved && !report.confirmedByMe;

  Future<bool> confirm(StudentReport report) async {
    if (!canConfirm(report)) return false;
    final int count;
    try {
      count = await service.confirmReport(report.id);
    } catch (_) {
      return false;
    }
    _community = [
      for (final r in _community)
        r.id == report.id
            ? r.copyWith(confirmations: count, confirmedByMe: true)
            : r,
    ];
    notifyListeners();
    return true;
  }

  Future<List<TimelineEntry>> timelineFor(String reportId) =>
      service.fetchTimeline(reportId);

  Future<String> photoUrl(String path) => service.signedImage(path);

  Future<StudentReport> submit(ReportDraft draft) async {
    final saved = await service.submit(draft);
    _mine = [saved, ..._mine];
    notifyListeners();
    unawaited(loadReports());
    return saved;
  }

  Future<void> loadOutbox() async {
    _outbox = await localDb.getOutbox();
    notifyListeners();
  }

  Future<void> queueOffline(ReportDraft draft) async {
    await localDb.addToOutbox(draft.asOutbox());
    await loadOutbox();
  }

  Future<int> sendOutbox() async {
    if (_sendingOutbox || !await isOnline()) return 0;
    _sendingOutbox = true;
    notifyListeners();
    var sent = 0;
    for (final draft in List.of(_outbox)) {
      try {
        await service.submit(draft);
        await localDb.deleteDraft(draft.id!);
        sent++;
      } catch (_) {
        break;
      }
    }
    _sendingOutbox = false;
    await loadOutbox();
    if (sent > 0) await loadReports();
    return sent;
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    final channel = _channel;
    if (channel != null) unawaited(service.stopWatching(channel));
    super.dispose();
  }
}
