import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';

class DailyLimitExceededException implements Exception {
  DailyLimitExceededException(this.message);
  final String message;

  @override
  String toString() => message;
}

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  static const int maxReportsPerDay = 1000000; // Unlimited practical daily capacity
  static const int maxTechsPerReport = 6;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'cement_maint_v1.db');
    final db = await openDatabase(
      path,
      version: 4,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE equipment (
            tag TEXT PRIMARY KEY,
            description TEXT NOT NULL DEFAULT '',
            type TEXT NOT NULL DEFAULT '',
            kw TEXT NOT NULL DEFAULT '',
            rpm TEXT NOT NULL DEFAULT '',
            amps TEXT NOT NULL DEFAULT '',
            voltage TEXT NOT NULL DEFAULT '',
            frame TEXT NOT NULL DEFAULT '',
            bearing_de TEXT NOT NULL DEFAULT '',
            bearing_nde TEXT NOT NULL DEFAULT '',
            grease_type TEXT NOT NULL DEFAULT '',
            make TEXT NOT NULL DEFAULT '',
            stock_qty TEXT NOT NULL DEFAULT '',
            notes TEXT NOT NULL DEFAULT ''
          )
        ''');

        await db.execute('''
          CREATE TABLE employees (
            code_no TEXT PRIMARY KEY,
            sap_no TEXT NOT NULL DEFAULT '',
            name TEXT NOT NULL DEFAULT '',
            job_title TEXT NOT NULL DEFAULT '',
            area TEXT NOT NULL DEFAULT ''
          )
        ''');

        await db.execute('''
          CREATE TABLE reports (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            report_date TEXT NOT NULL,
            daily_seq INTEGER NOT NULL,
            equipment_tag TEXT NOT NULL,
            equipment_name TEXT NOT NULL,
            work_type TEXT NOT NULL,
            work_details TEXT NOT NULL,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');

        await db.execute('CREATE INDEX idx_reports_date ON reports(report_date)');
        await db.execute('CREATE INDEX idx_reports_tag ON reports(equipment_tag)');

        await db.execute('''
          CREATE TABLE report_technicians (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            report_id INTEGER NOT NULL,
            code_no TEXT NOT NULL,
            sap_no TEXT NOT NULL DEFAULT '',
            name TEXT NOT NULL,
            job_title TEXT NOT NULL DEFAULT '',
            performance_score INTEGER NOT NULL DEFAULT 100,
            position_order INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY (report_id) REFERENCES reports(id) ON DELETE CASCADE
          )
        ''');

        await db.execute('CREATE INDEX idx_rt_report ON report_technicians(report_id)');
        await db.execute('CREATE INDEX idx_rt_code ON report_technicians(code_no)');
        await db.execute('CREATE INDEX idx_rt_sap ON report_technicians(sap_no)');

        await db.execute('''
          CREATE TABLE attendance (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            employee_code TEXT NOT NULL,
            attendance_date TEXT NOT NULL,
            status TEXT NOT NULL,
            shift_from TEXT NOT NULL DEFAULT '',
            shift_to TEXT NOT NULL DEFAULT '',
            notes TEXT NOT NULL DEFAULT '',
            updated_at TEXT NOT NULL,
            UNIQUE(employee_code, attendance_date)
          )
        ''');
        await db.execute('CREATE INDEX idx_attendance_employee_date ON attendance(employee_code, attendance_date)');

        await db.execute('''
          CREATE TABLE evaluations (
            employee_code TEXT PRIMARY KEY,
            score INTEGER NOT NULL DEFAULT 0,
            notes TEXT NOT NULL DEFAULT '',
            updated_at TEXT NOT NULL
          )
        ''');

        await db.execute('''CREATE TABLE work_categories (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL COLLATE NOCASE UNIQUE,
          description TEXT NOT NULL DEFAULT '',
          is_active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )''');
        final now = DateTime.now().toIso8601String();
        for (final wt in WorkType.values) {
          await db.insert('work_categories', {
            'name': wt.labelEn, 'description': wt.labelAr,
            'is_active': 1, 'created_at': now, 'updated_at': now,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute("ALTER TABLE report_technicians ADD COLUMN performance_score INTEGER NOT NULL DEFAULT 100");
        }
        if (oldVersion < 3) {
          await db.execute('''CREATE TABLE attendance (id INTEGER PRIMARY KEY AUTOINCREMENT, employee_code TEXT NOT NULL, attendance_date TEXT NOT NULL, status TEXT NOT NULL, shift_from TEXT NOT NULL DEFAULT '', shift_to TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', updated_at TEXT NOT NULL, UNIQUE(employee_code, attendance_date))''');
          await db.execute('CREATE INDEX idx_attendance_employee_date ON attendance(employee_code, attendance_date)');
        }
        if (oldVersion < 4) {
          await db.execute('''CREATE TABLE work_categories (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE, description TEXT NOT NULL DEFAULT '', is_active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)''');
          final now = DateTime.now().toIso8601String();
          for (final wt in WorkType.values) {
            await db.insert('work_categories', {'name': wt.labelEn, 'description': wt.labelAr, 'is_active': 1, 'created_at': now, 'updated_at': now}, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
        }
      },
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
    );

    await _seedIfNeeded(db);
    return db;
  }

  Future<void> _seedIfNeeded(Database db) async {
    final eqCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM equipment'),
        ) ??
        0;
    if (eqCount == 0) {
      final raw = await rootBundle.loadString('assets/data/equipment.json');
      final list = jsonDecode(raw) as List<dynamic>;
      final batch = db.batch();
      for (final item in list) {
        final eq = EquipmentItem.fromMap(item as Map<String, dynamic>);
        if (eq.tag.isNotEmpty) {
          batch.insert(
            'equipment',
            eq.toDbMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      await batch.commit(noResult: true);
    }

    final empCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM employees'),
        ) ??
        0;
    if (empCount == 0) {
      final raw = await rootBundle.loadString('assets/data/employees.json');
      final list = jsonDecode(raw) as List<dynamic>;
      final batch = db.batch();
      for (final item in list) {
        final emp = Employee.fromMap(item as Map<String, dynamic>);
        if (emp.codeNo.isNotEmpty) {
          batch.insert(
            'employees',
            emp.toDbMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      await batch.commit(noResult: true);
    }
  }

  // -------------------- EQUIPMENT --------------------

  Future<List<EquipmentItem>> getAllEquipment() async {
    final db = await database;
    final rows = await db.query('equipment', orderBy: 'tag ASC');
    return rows.map(EquipmentItem.fromMap).toList();
  }

  Future<EquipmentItem?> getEquipmentByTag(String tag) async {
    final db = await database;
    final cleaned = tag.trim();
    if (cleaned.isEmpty) return null;
    final rows = await db.query(
      'equipment',
      where: 'LOWER(tag) = LOWER(?)',
      whereArgs: [cleaned],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return EquipmentItem.fromMap(rows.first);
  }

  Future<void> upsertEquipment(EquipmentItem item) async {
    final db = await database;
    await db.insert(
      'equipment',
      item.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> upsertEquipmentBatch(List<EquipmentItem> items) async {
    final db = await database;
    final batch = db.batch();
    var count = 0;
    for (final item in items) {
      if (item.tag.trim().isEmpty) continue;
      batch.insert(
        'equipment',
        item.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      count++;
    }
    await batch.commit(noResult: true);
    return count;
  }

  Future<void> deleteEquipment(String tag) async {
    final db = await database;
    await db.delete('equipment', where: 'tag = ?', whereArgs: [tag]);
  }

  // -------------------- EMPLOYEES --------------------

  Future<List<Employee>> getAllEmployees() async {
    final db = await database;
    final rows = await db.query('employees', orderBy: 'CAST(code_no AS INTEGER) ASC, name ASC');
    return rows.map(Employee.fromMap).toList();
  }

  Future<Employee?> lookupEmployee(String codeOrSap) async {
    final db = await database;
    final q = codeOrSap.trim();
    if (q.isEmpty) return null;
    final rows = await db.query(
      'employees',
      where: 'LOWER(code_no) = LOWER(?) OR (sap_no != "" AND LOWER(sap_no) = LOWER(?))',
      whereArgs: [q, q],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Employee.fromMap(rows.first);
  }

  Future<void> upsertEmployee(Employee emp) async {
    final db = await database;
    await db.insert(
      'employees',
      emp.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> upsertEmployeeBatch(List<Employee> list) async {
    final db = await database;
    final batch = db.batch();
    var count = 0;
    for (final emp in list) {
      if (emp.codeNo.trim().isEmpty || emp.name.trim().isEmpty) continue;
      batch.insert(
        'employees',
        emp.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      count++;
    }
    await batch.commit(noResult: true);
    return count;
  }

  Future<void> deleteEmployee(String codeNo) async {
    final db = await database;
    await db.delete('employees', where: 'code_no = ?', whereArgs: [codeNo]);
  }

  // -------------------- REPORTS --------------------

  Future<int> countReportsForDate(String date) async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM reports WHERE report_date = ?', [date]),
        ) ??
        0;
  }

  Future<List<MaintenanceReport>> _hydrateReports(Database db, List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return [];
    final ids = rows.map((r) => r['id'] as int).toList();
    final placeholders = List.filled(ids.length, '?').join(',');
    final techRows = await db.rawQuery(
      'SELECT * FROM report_technicians WHERE report_id IN ($placeholders) ORDER BY position_order ASC, id ASC',
      ids,
    );
    final techsByReport = <int, List<ReportTechnician>>{};
    for (final tr in techRows) {
      final rid = tr['report_id'] as int;
      techsByReport.putIfAbsent(rid, () => []).add(ReportTechnician.fromMap(tr));
    }

    return rows.map((r) {
      final id = r['id'] as int;
      return MaintenanceReport(
        id: id,
        reportDate: (r['report_date'] ?? '').toString(),
        dailySeq: (r['daily_seq'] as int?) ?? 1,
        equipmentTag: (r['equipment_tag'] ?? '').toString(),
        equipmentName: (r['equipment_name'] ?? '').toString(),
        workType: WorkType.fromKey((r['work_type'] ?? '').toString()),
        workDetails: (r['work_details'] ?? '').toString(),
        technicians: techsByReport[id] ?? const [],
        createdAt: (r['created_at'] ?? '').toString(),
        updatedAt: (r['updated_at'] ?? '').toString(),
      );
    }).toList();
  }

  Future<List<MaintenanceReport>> getReportsByDate(String date) async {
    final db = await database;
    final rows = await db.query(
      'reports',
      where: 'report_date = ?',
      whereArgs: [date],
      orderBy: 'daily_seq ASC, id ASC',
    );
    return _hydrateReports(db, rows);
  }

  Future<List<MaintenanceReport>> getReportsByEquipmentTag(
    String tag, {
    WorkType? workType,
  }) async {
    final db = await database;
    final whereClauses = <String>['LOWER(equipment_tag) = LOWER(?)'];
    final args = <dynamic>[tag.trim()];
    if (workType != null) {
      whereClauses.add('work_type = ?');
      args.add(workType.key);
    }
    final rows = await db.query(
      'reports',
      where: whereClauses.join(' AND '),
      whereArgs: args,
      orderBy: 'report_date DESC, daily_seq DESC, id DESC',
    );
    return _hydrateReports(db, rows);
  }

  Future<List<MaintenanceReport>> getReportsByEmployee(
    String codeNo, {
    String? sapNo,
    WorkType? workType,
    String? fromDate,
    String? toDate,
  }) async {
    final db = await database;
    final whereClauses = <String>[];
    final args = <dynamic>[];

    if (sapNo != null && sapNo.trim().isNotEmpty) {
      whereClauses.add(
        '(LOWER(rt.code_no) = LOWER(?) OR (rt.sap_no != "" AND LOWER(rt.sap_no) = LOWER(?)))',
      );
      args.add(codeNo.trim());
      args.add(sapNo.trim());
    } else {
      whereClauses.add('(LOWER(rt.code_no) = LOWER(?) OR LOWER(rt.sap_no) = LOWER(?))');
      args.add(codeNo.trim());
      args.add(codeNo.trim());
    }

    if (workType != null) {
      whereClauses.add('r.work_type = ?');
      args.add(workType.key);
    }
    if (fromDate != null && fromDate.isNotEmpty) {
      whereClauses.add('r.report_date >= ?');
      args.add(fromDate);
    }
    if (toDate != null && toDate.isNotEmpty) {
      whereClauses.add('r.report_date <= ?');
      args.add(toDate);
    }

    final rows = await db.rawQuery('''
      SELECT DISTINCT r.*
      FROM reports r
      INNER JOIN report_technicians rt ON rt.report_id = r.id
      WHERE ${whereClauses.join(' AND ')}
      ORDER BY r.report_date DESC, r.daily_seq DESC, r.id DESC
    ''', args);
    return _hydrateReports(db, rows);
  }

  Future<int> saveReport(MaintenanceReport report) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();

    return db.transaction((txn) async {
      if (report.id == null) {
        final maxSeq = Sqflite.firstIntValue(
              await txn.rawQuery(
                'SELECT MAX(daily_seq) FROM reports WHERE report_date = ?',
                [report.reportDate],
              ),
            ) ??
            0;
        final reportId = await txn.insert('reports', {
          'report_date': report.reportDate,
          'daily_seq': maxSeq + 1,
          'equipment_tag': report.equipmentTag.trim(),
          'equipment_name': report.equipmentName.trim(),
          'work_type': report.workType.key,
          'work_details': report.workDetails.trim(),
          'created_at': now,
          'updated_at': now,
        });
        for (var i = 0; i < report.technicians.length && i < maxTechsPerReport; i++) {
          final t = report.technicians[i];
          await txn.insert('report_technicians', {
            'report_id': reportId,
            'code_no': t.codeNo.trim(),
            'sap_no': t.sapNo.trim(),
            'name': t.name.trim(),
            'job_title': t.jobTitle.trim(),
            'performance_score': t.performanceScore.clamp(0, 100),
            'position_order': i,
          });
        }
        return reportId;
      } else {
        // Check if date changed and target date is already full
        final prevRows = await txn.query(
          'reports',
          columns: ['report_date', 'daily_seq'],
          where: 'id = ?',
          whereArgs: [report.id],
          limit: 1,
        );
        var seq = report.dailySeq;
        if (prevRows.isNotEmpty) {
          final prevDate = prevRows.first['report_date'] as String;
          if (prevDate != report.reportDate) {
            final maxSeq = Sqflite.firstIntValue(
                  await txn.rawQuery(
                    'SELECT MAX(daily_seq) FROM reports WHERE report_date = ?',
                    [report.reportDate],
                  ),
                ) ??
                0;
            seq = maxSeq + 1;
          }
        }
        await txn.update(
          'reports',
          {
            'report_date': report.reportDate,
            'daily_seq': seq,
            'equipment_tag': report.equipmentTag.trim(),
            'equipment_name': report.equipmentName.trim(),
            'work_type': report.workType.key,
            'work_details': report.workDetails.trim(),
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [report.id],
        );
        await txn.delete('report_technicians', where: 'report_id = ?', whereArgs: [report.id]);
        for (var i = 0; i < report.technicians.length && i < maxTechsPerReport; i++) {
          final t = report.technicians[i];
          await txn.insert('report_technicians', {
            'report_id': report.id,
            'code_no': t.codeNo.trim(),
            'sap_no': t.sapNo.trim(),
            'name': t.name.trim(),
            'job_title': t.jobTitle.trim(),
            'performance_score': t.performanceScore.clamp(0, 100),
            'position_order': i,
          });
        }
        return report.id!;
      }
    });
  }

  Future<void> deleteReport(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('reports', columns: ['report_date'], where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return;
      final date = rows.first['report_date'] as String;
      await txn.delete('reports', where: 'id = ?', whereArgs: [id]);
      // Renumber remaining reports for that day cleanly 1..N
      final rem = await txn.query(
        'reports',
        columns: ['id'],
        where: 'report_date = ?',
        whereArgs: [date],
        orderBy: 'daily_seq ASC, id ASC',
      );
      for (var i = 0; i < rem.length; i++) {
        await txn.update(
          'reports',
          {'daily_seq': i + 1},
          where: 'id = ?',
          whereArgs: [rem[i]['id']],
        );
      }
    });
  }

  Future<int> getTotalReportsCount() async {
    final db = await database;
    return Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM reports')) ?? 0;
  }

  Future<List<String>> getReportedDatesDesc({int limit = 60}) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT DISTINCT report_date FROM reports ORDER BY report_date DESC LIMIT ?',
      [limit],
    );
    return rows.map((r) => r['report_date'] as String).toList();
  }

  Future<List<String>> getEquipmentTagsWithReports() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT DISTINCT equipment_tag FROM reports ORDER BY equipment_tag ASC',
    );
    return rows.map((r) => r['equipment_tag'] as String).toList();
  }

  // -------------------- WORK CATEGORY MASTER DATA --------------------
  Future<List<Map<String, dynamic>>> getWorkCategories({bool activeOnly = false}) async {
    final db = await database;
    return db.query('work_categories', where: activeOnly ? 'is_active = 1' : null, orderBy: 'name COLLATE NOCASE ASC');
  }

  Future<void> saveWorkCategory({int? id, required String name, String description = '', bool active = true}) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final values = {'name': name.trim(), 'description': description.trim(), 'is_active': active ? 1 : 0, 'updated_at': now};
    if (name.trim().isEmpty) throw ArgumentError('Category name is required');
    if (id == null) {
      await db.insert('work_categories', {...values, 'created_at': now});
    } else {
      await db.update('work_categories', values, where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<void> deleteWorkCategory(int id) async {
    final db = await database;
    await db.update('work_categories', {'is_active': 0, 'updated_at': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [id]);
  }

  // -------------------- EVALUATIONS --------------------

  Future<EmployeeEvaluation?> getEvaluation(String employeeCode) async {
    final db = await database;
    final rows = await db.query(
      'evaluations',
      where: 'LOWER(employee_code) = LOWER(?)',
      whereArgs: [employeeCode.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return EmployeeEvaluation.fromMap(rows.first);
  }

  Future<void> saveEvaluation(EmployeeEvaluation eval) async {
    final db = await database;
    await db.insert(
      'evaluations',
      eval.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // -------------------- ATTENDANCE & SHIFT RECORDS --------------------

  Future<void> saveAttendance({required String employeeCode, required String date, required String status, String shiftFrom = '', String shiftTo = '', String notes = ''}) async {
    final db = await database;
    await db.insert('attendance', {
      'employee_code': employeeCode.trim(), 'attendance_date': date, 'status': status,
      'shift_from': shiftFrom, 'shift_to': shiftTo, 'notes': notes,
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getAttendance(String employeeCode, {String? fromDate, String? toDate}) async {
    final db = await database;
    final clauses = <String>['employee_code = ?'];
    final args = <Object?>[employeeCode.trim()];
    if (fromDate != null) { clauses.add('attendance_date >= ?'); args.add(fromDate); }
    if (toDate != null) { clauses.add('attendance_date <= ?'); args.add(toDate); }
    return db.query('attendance', where: clauses.join(' AND '), whereArgs: args, orderBy: 'attendance_date DESC');
  }

  Future<Map<String, int>> getAttendanceSummary(String employeeCode, {String? fromDate, String? toDate}) async {
    final rows = await getAttendance(employeeCode, fromDate: fromDate, toDate: toDate);
    final result = <String, int>{'Present': 0, 'Absent': 0, 'Sick Leave': 0, 'Annual Leave': 0, 'Shift Change': 0};
    for (final row in rows) { final key = row['status']?.toString() ?? ''; result[key] = (result[key] ?? 0) + 1; }
    return result;
  }

  // -------------------- BACKUP & RESTORE --------------------

  Future<String> exportBackupJson() async {
    final db = await database;
    final equipment = await db.query('equipment');
    final employees = await db.query('employees');
    final reports = await db.query('reports', orderBy: 'id ASC');
    final techs = await db.query('report_technicians', orderBy: 'id ASC');
    final evals = await db.query('evaluations');
    final attendance = await db.query('attendance');
    final categories = await db.query('work_categories');

    final payload = {
      'app': 'CementMaintLog',
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'equipment': equipment,
      'employees': employees,
      'reports': reports,
      'report_technicians': techs,
      'evaluations': evals,
      'attendance': attendance,
      'work_categories': categories,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<Map<String, int>> restoreBackupJson(String rawJson) async {
    final map = jsonDecode(rawJson) as Map<String, dynamic>;
    final db = await database;
    var eqCount = 0;
    var empCount = 0;
    var repCount = 0;

    await db.transaction((txn) async {
      final eqList = (map['equipment'] as List<dynamic>?) ?? [];
      for (final row in eqList) {
        await txn.insert(
          'equipment',
          Map<String, dynamic>.from(row as Map),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        eqCount++;
      }

      final empList = (map['employees'] as List<dynamic>?) ?? [];
      for (final row in empList) {
        await txn.insert(
          'employees',
          Map<String, dynamic>.from(row as Map),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        empCount++;
      }

      final repList = (map['reports'] as List<dynamic>?) ?? [];
      final techList = (map['report_technicians'] as List<dynamic>?) ?? [];
      final techsByOldId = <int, List<Map<String, dynamic>>>{};
      for (final tr in techList) {
        final m = Map<String, dynamic>.from(tr as Map);
        final rid = (m['report_id'] as num?)?.toInt() ?? -1;
        techsByOldId.putIfAbsent(rid, () => []).add(m);
      }

      if (repList.isNotEmpty) {
        await txn.delete('report_technicians');
        await txn.delete('reports');
        for (final r in repList) {
          final m = Map<String, dynamic>.from(r as Map);
          final oldId = (m['id'] as num?)?.toInt() ?? -1;
          m.remove('id');
          final newId = await txn.insert('reports', m);
          for (final tm in (techsByOldId[oldId] ?? const [])) {
            tm.remove('id');
            tm['report_id'] = newId;
            await txn.insert('report_technicians', tm);
          }
          repCount++;
        }
      }

      final categoryList = (map['work_categories'] as List<dynamic>?) ?? [];
      for (final row in categoryList) {
        final category = Map<String, dynamic>.from(row as Map);
        category.remove('id');
        await txn.insert('work_categories', category, conflictAlgorithm: ConflictAlgorithm.ignore);
      }

      final attendanceList = (map['attendance'] as List<dynamic>?) ?? [];
      for (final row in attendanceList) {
        await txn.insert('attendance', Map<String, dynamic>.from(row as Map), conflictAlgorithm: ConflictAlgorithm.replace);
      }

      final evalList = (map['evaluations'] as List<dynamic>?) ?? [];
      for (final ev in evalList) {
        await txn.insert(
          'evaluations',
          Map<String, dynamic>.from(ev as Map),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    return {
      'equipment': eqCount,
      'employees': empCount,
      'reports': repCount,
    };
  }
}
