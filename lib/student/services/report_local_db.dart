import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/report_draft.dart';
import '../models/student_report.dart';

class ReportLocalDb {
  ReportLocalDb._();

  @visibleForTesting
  ReportLocalDb.forTesting();

  static final ReportLocalDb instance = ReportLocalDb._();

  Database? _db;

  Future<Database> get database async {
    _db ??= await openDatabase(
      join(await getDatabasesPath(), 'tarepair_student.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE report_drafts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            kind TEXT NOT NULL,
            category TEXT,
            place TEXT,
            room TEXT,
            title TEXT,
            description TEXT,
            latitude REAL,
            longitude REAL,
            is_safety_risk INTEGER NOT NULL DEFAULT 0,
            blocks_room_use INTEGER NOT NULL DEFAULT 0,
            is_getting_worse INTEGER NOT NULL DEFAULT 0,
            photo_paths TEXT NOT NULL DEFAULT '[]',
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE cached_reports (
            id TEXT PRIMARY KEY,
            owner_id TEXT NOT NULL,
            data TEXT NOT NULL,
            cached_at TEXT NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  Future<ReportDraft?> getFormDraft() async {
    final db = await database;
    final rows = await db.query(
      'report_drafts',
      where: 'kind = ?',
      whereArgs: [ReportDraft.formKind],
      limit: 1,
    );
    return rows.isEmpty ? null : ReportDraft.fromMap(rows.first);
  }

  Future<void> saveFormDraft(ReportDraft draft) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'report_drafts',
        where: 'kind = ?',
        whereArgs: [ReportDraft.formKind],
      );
      await txn.insert('report_drafts', {
        ...draft.toMap(),
        'kind': ReportDraft.formKind,
      });
    });
  }

  Future<void> clearFormDraft() async {
    final db = await database;
    await db.delete(
      'report_drafts',
      where: 'kind = ?',
      whereArgs: [ReportDraft.formKind],
    );
  }

  Future<List<ReportDraft>> getOutbox() async {
    final db = await database;
    final rows = await db.query(
      'report_drafts',
      where: 'kind = ?',
      whereArgs: [ReportDraft.outboxKind],
      orderBy: 'updated_at',
    );
    return rows.map(ReportDraft.fromMap).toList();
  }

  Future<void> addToOutbox(ReportDraft draft) async {
    final db = await database;
    await db.insert('report_drafts', {
      ...draft.toMap(),
      'kind': ReportDraft.outboxKind,
    });
  }

  Future<void> deleteDraft(int id) async {
    final db = await database;
    await db.delete('report_drafts', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> cacheReports(String ownerId, List<StudentReport> reports) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.delete(
        'cached_reports',
        where: 'owner_id = ?',
        whereArgs: [ownerId],
      );
      for (final report in reports) {
        await txn.insert('cached_reports', {
          'id': report.id,
          'owner_id': ownerId,
          'data': jsonEncode(report.toCacheMap()),
          'cached_at': now,
        });
      }
    });
  }

  Future<List<StudentReport>> getCachedReports(String ownerId) async {
    final db = await database;
    final rows = await db.query(
      'cached_reports',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
    );
    final reports = rows
        .map(
          (row) => StudentReport.fromMap(
            jsonDecode(row['data'] as String) as Map<String, dynamic>,
          ),
        )
        .toList();
    reports.sort(
      (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
        a.createdAt ?? DateTime(2000),
      ),
    );
    return reports;
  }
}
