import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/report.dart';

class AdminLocalStore {
  AdminLocalStore._();
  static final instance = AdminLocalStore._();
  Future<Database>? _opening;

  Future<Database> get _db => _opening ??= _open();

  Future<Database> _open() async => openDatabase(
    p.join(await getDatabasesPath(), 'tarepair_admin_v1.db'),
    version: 3,
    onUpgrade: (db, old, _) async {
      if (old < 2) await _createExtras(db);
      if (old < 3) await _createBookmarks(db);
    },
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE snapshots (account TEXT PRIMARY KEY, '
        'saved_at TEXT NOT NULL, payload TEXT NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE assignment_drafts (account TEXT NOT NULL, '
        'report_id TEXT NOT NULL, report_version TEXT NOT NULL, '
        'team TEXT, priority TEXT NOT NULL, deadline TEXT, '
        'saved_at TEXT NOT NULL, PRIMARY KEY(account, report_id))',
      );
      await _createExtras(db);
      await _createBookmarks(db);
    },
  );

  static Future<void> _createExtras(Database db) async {
    await db.execute(
      'CREATE TABLE admin_preferences (account TEXT PRIMARY KEY, payload TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE status_drafts (account TEXT NOT NULL, report_id TEXT NOT NULL, '
      'report_version TEXT NOT NULL, resolve INTEGER NOT NULL, saved_at TEXT NOT NULL, '
      'PRIMARY KEY(account, report_id))',
    );
  }

  static Future<void> _createBookmarks(Database db) async {
    await db.execute(
      'CREATE TABLE bookmarks (account TEXT NOT NULL, report_id TEXT NOT NULL, '
      'saved_at TEXT NOT NULL, PRIMARY KEY(account, report_id))',
    );
  }

  Future<Set<String>> bookmarks(String account) async {
    final db = await _db;
    await db.delete(
      'bookmarks',
      where: 'account = ? AND saved_at < ?',
      whereArgs: [
        account,
        DateTime.now()
            .toUtc()
            .subtract(const Duration(days: 30))
            .toIso8601String(),
      ],
    );
    final rows = await db.query(
      'bookmarks',
      where: 'account = ?',
      whereArgs: [account],
    );
    return rows.map((row) => row['report_id'] as String).toSet();
  }

  Future<void> setBookmark(String account, String id, bool marked) async {
    final db = await _db;
    if (!marked) {
      await db.delete(
        'bookmarks',
        where: 'account = ? AND report_id = ?',
        whereArgs: [account, id],
      );
      return;
    }
    await db.insert('bookmarks', {
      'account': account,
      'report_id': id,
      'saved_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> savePreferences(String account, Data values) async {
    await (await _db).insert('admin_preferences', {
      'account': account,
      'payload': jsonEncode(values),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Data> preferences(String account) async {
    final rows = await (await _db).query(
      'admin_preferences',
      where: 'account = ?',
      whereArgs: [account],
    );
    if (rows.isEmpty) return {};
    return Map<String, dynamic>.from(
      jsonDecode(rows.single['payload'] as String) as Map,
    );
  }

  Future<void> saveStatusDraft(
    String account,
    Report report,
    bool resolve,
  ) async {
    await (await _db).insert('status_drafts', {
      'account': account,
      'report_id': report.id,
      'report_version': report.version,
      'resolve': resolve ? 1 : 0,
      'saved_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool?> statusDraft(String account, Report report) async {
    final rows = await (await _db).query(
      'status_drafts',
      where: 'account = ? AND report_id = ?',
      whereArgs: [account, report.id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    if (row['report_version'] != report.version ||
        DateTime.now().toUtc().difference(
              DateTime.parse(row['saved_at'] as String),
            ) >
            const Duration(days: 7)) {
      await removeStatusDraft(account, report.id);
      return null;
    }
    return row['resolve'] == 1;
  }

  Future<void> removeStatusDraft(String account, String reportId) async {
    await (await _db).delete(
      'status_drafts',
      where: 'account = ? AND report_id = ?',
      whereArgs: [account, reportId],
    );
  }

  Future<void> saveSnapshot(String account, Data aggregates) async {
    final db = await _db;
    await db.insert('snapshots', {
      'account': account,
      'saved_at': DateTime.now().toUtc().toIso8601String(),
      'payload': jsonEncode(aggregates),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Data?> snapshot(String account) async {
    final rows = await (await _db).query(
      'snapshots',
      where: 'account = ?',
      whereArgs: [account],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final saved = DateTime.parse(row['saved_at'] as String);
    if (DateTime.now().toUtc().difference(saved) > const Duration(days: 1)) {
      return null;
    }
    return {
      ...Map<String, dynamic>.from(jsonDecode(row['payload'] as String) as Map),
      'saved_at': row['saved_at'],
    };
  }

  Future<void> saveAssignment({
    required String account,
    required Report report,
    required String? team,
    required String priority,
    required DateTime? deadline,
  }) async {
    await (await _db).insert('assignment_drafts', {
      'account': account,
      'report_id': report.id,
      'report_version': report.version,
      'team': team,
      'priority': priority,
      'deadline': deadline == null ? null : dateOnly(deadline),
      'saved_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Data?> assignment(String account, Report report) async {
    final rows = await (await _db).query(
      'assignment_drafts',
      where: 'account = ? AND report_id = ?',
      whereArgs: [account, report.id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final saved = DateTime.parse(row['saved_at'] as String);
    if (row['report_version'] != report.version ||
        DateTime.now().toUtc().difference(saved) > const Duration(days: 7)) {
      await removeAssignment(account, report.id);
      return null;
    }
    return Map<String, dynamic>.from(row);
  }

  Future<void> removeAssignment(String account, String reportId) async {
    await (await _db).delete(
      'assignment_drafts',
      where: 'account = ? AND report_id = ?',
      whereArgs: [account, reportId],
    );
  }

  Future<void> clear(String account) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final table in [
        'snapshots',
        'assignment_drafts',
        'admin_preferences',
        'status_drafts',
        'bookmarks',
      ]) {
        await txn.delete(table, where: 'account = ?', whereArgs: [account]);
      }
    });
  }
}
