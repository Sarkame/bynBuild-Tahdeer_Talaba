import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class Db {
  Db._();
  static final Db I = Db._();
  Database? _database;

  Future<Database> get _db async {
    _database ??= await openDatabase(
      join(await getDatabasesPath(), 'tahdeer_v2.db'),
      version: 3,
      onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: (d, _) async {
        await d.execute('CREATE TABLE users(id INTEGER PRIMARY KEY AUTOINCREMENT, display_name TEXT, full_name TEXT, email TEXT UNIQUE NOT NULL, phone TEXT, dial_iso TEXT, password_hash TEXT, salt TEXT, provider TEXT NOT NULL)');
        await d.execute('CREATE TABLE school(id INTEGER PRIMARY KEY CHECK(id = 1), name TEXT, director TEXT, email TEXT, phone TEXT, dial_iso TEXT)');
        await d.execute('CREATE TABLE classes(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT UNIQUE NOT NULL, deleted_at TEXT)');
        await d.execute('CREATE TABLE students(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, class_id INTEGER, deleted_at TEXT, FOREIGN KEY(class_id) REFERENCES classes(id) ON DELETE SET NULL)');
        await d.execute('CREATE TABLE attendance(id INTEGER PRIMARY KEY AUTOINCREMENT, day TEXT NOT NULL, student_id INTEGER NOT NULL, status INTEGER NOT NULL, UNIQUE(day, student_id), FOREIGN KEY(student_id) REFERENCES students(id) ON DELETE CASCADE)');
        await d.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)');
      },
      onUpgrade: (d, oldV, _) async {
        if (oldV < 3) await d.execute('ALTER TABLE users ADD COLUMN display_name TEXT');
        if (oldV < 2) {
          await d.execute('ALTER TABLE classes ADD COLUMN deleted_at TEXT');
          await d.execute('ALTER TABLE students ADD COLUMN deleted_at TEXT');
        }
      },
    );
    return _database!;
  }

  String _hash(String salt, String pw) => sha256.convert(utf8.encode('$salt:$pw')).toString();
  String _digits(String s) => s.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');
  String _newSalt() => base64Url.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));

  // ---------- Settings / session ----------
  Future<String?> getSetting(String k) async {
    final r = await (await _db).query('settings', where: 'key = ?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['value'] as String?;
  }

  Future<void> setSetting(String k, String? v) async {
    final d = await _db;
    if (v == null) {
      await d.delete('settings', where: 'key = ?', whereArgs: [k]);
    } else {
      await d.insert('settings', {'key': k, 'value': v}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<String?> session() => getSetting('session');

  // ---------- Accounts ----------
  Future<String?> register({
    required String name,
    required String email,
    required String phone,
    required String dialIso,
    required String password,
  }) async {
    final d = await _db;
    final mail = email.trim().toLowerCase();
    final exists = await d.query('users', where: 'email = ?', whereArgs: [mail]);
    if (exists.isNotEmpty) return 'هذا البريد مسجل مسبقاً';
    final salt = _newSalt();
    await d.insert('users', {
      'full_name': name.trim(),
      'display_name': name.trim().split(RegExp(r'\s+')).first,
      'email': mail,
      'phone': _digits(phone),
      'dial_iso': dialIso,
      'password_hash': _hash(salt, password),
      'salt': salt,
      'provider': 'password',
    });
    await setSetting('session', mail);
    return null;
  }

  Future<bool> login(String email, String password) async {
    final rows = await (await _db).query('users', where: 'email = ?', whereArgs: [email.trim().toLowerCase()]);
    if (rows.isEmpty || rows.first['password_hash'] == null) return false;
    final r = rows.first;
    if (_hash(r['salt'] as String, password) != r['password_hash']) return false;
    await setSetting('session', r['email'] as String);
    return true;
  }

  Future<void> loginWithGoogle(String email, String name) async {
    final d = await _db;
    final mail = email.trim().toLowerCase();
    final rows = await d.query('users', where: 'email = ?', whereArgs: [mail]);
    if (rows.isEmpty) {
      await d.insert('users', {'full_name': name, 'email': mail, 'provider': 'google', 'display_name': name.trim().split(RegExp(r'\s+')).first});
    }
    await setSetting('session', mail);
  }

  Future<bool> resetPassword(String email, String phone, String newPassword) async {
    final d = await _db;
    final rows = await d.query('users', where: 'email = ?', whereArgs: [email.trim().toLowerCase()]);
    if (rows.isEmpty) return false;
    final r = rows.first;
    final given = _digits(phone);
    if (given.isEmpty || _digits((r['phone'] as String?) ?? '') != given) return false;
    final salt = _newSalt();
    await d.update('users', {'password_hash': _hash(salt, newPassword), 'salt': salt, 'provider': 'password'},
        where: 'id = ?', whereArgs: [r['id']]);
    return true;
  }

  Future<void> updateProfile({
    required String name,
    required String displayName,
    required String phone,
    required String dialIso,
  }) async {
    final e = await session();
    if (e == null) return;
    final first = name.trim().split(RegExp(r'\s+')).first;
    await (await _db).update(
      'users',
      {
        'full_name': name.trim(),
        'display_name': displayName.trim().isEmpty ? first : displayName.trim(),
        'phone': _digits(phone),
        'dial_iso': dialIso,
      },
      where: 'email = ?',
      whereArgs: [e],
    );
  }

  Future<bool> changePassword(String oldPw, String newPw) async {
    final e = await session();
    if (e == null) return false;
    final db = await _db;
    final rows = await db.query('users', where: 'email = ?', whereArgs: [e]);
    if (rows.isEmpty || rows.first['password_hash'] == null) return false;
    final r = rows.first;
    if (_hash(r['salt'] as String, oldPw) != r['password_hash']) return false;
    final salt = _newSalt();
    await db.update('users', {'password_hash': _hash(salt, newPw), 'salt': salt},
        where: 'id = ?', whereArgs: [r['id']]);
    return true;
  }

  Future<Map<String, Object?>?> currentUser() async {
    final e = await session();
    if (e == null) return null;
    final r = await (await _db).query('users', where: 'email = ?', whereArgs: [e]);
    return r.isEmpty ? null : r.first;
  }

  // ---------- School ----------
  Future<Map<String, Object?>> getSchool() async {
    final r = await (await _db).query('school', where: 'id = 1');
    return r.isEmpty ? <String, Object?>{} : r.first;
  }

  Future<void> saveSchool(Map<String, Object?> m) async {
    await (await _db).insert('school', <String, Object?>{'id': 1, ...m}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- Classes ----------
  Future<List<Map<String, Object?>>> classes() async =>
      (await _db).query('classes', where: 'deleted_at IS NULL', orderBy: 'name');

  Future<bool> addClass(String name) async {
    try {
      await (await _db).insert('classes', {'name': name});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// ينقل الصف وطلابه إلى المهملات بنفس التوقيت لتتم استعادتهم معاً.
  Future<void> deleteClass(int id) async {
    final d = await _db;
    final ts = DateTime.now().toIso8601String();
    await d.transaction((t) async {
      await t.update('classes', {'deleted_at': ts}, where: 'id = ?', whereArgs: [id]);
      await t.update('students', {'deleted_at': ts}, where: 'class_id = ? AND deleted_at IS NULL', whereArgs: [id]);
    });
  }

  // ---------- Students ----------
  Future<List<Map<String, Object?>>> students() async => (await _db).rawQuery(
      'SELECT s.id, s.name, s.class_id, c.name AS class_name FROM students s '
      'LEFT JOIN classes c ON c.id = s.class_id AND c.deleted_at IS NULL '
      'WHERE s.deleted_at IS NULL ORDER BY s.name');

  Future<void> addStudents(List<String> names, int? classId) async {
    final d = await _db;
    await d.transaction((t) async {
      for (final n in names) {
        await t.insert('students', {'name': n, 'class_id': classId});
      }
    });
  }

  Future<void> deleteStudent(int id) async => (await _db).update(
      'students', {'deleted_at': DateTime.now().toIso8601String()},
      where: 'id = ?', whereArgs: [id]);

  // ---------- Trash ----------
  Future<List<Map<String, Object?>>> trashItems() async {
    final d = await _db;
    final classes = await d.rawQuery(
        'SELECT c.id, c.name, c.deleted_at, (SELECT COUNT(*) FROM students s '
        'WHERE s.class_id = c.id AND s.deleted_at = c.deleted_at) AS count '
        'FROM classes c WHERE c.deleted_at IS NOT NULL');
    final students = await d.rawQuery(
        'SELECT s.id, s.name, s.deleted_at, c.name AS class_name FROM students s '
        'LEFT JOIN classes c ON c.id = s.class_id '
        'WHERE s.deleted_at IS NOT NULL AND (c.id IS NULL OR c.deleted_at IS NULL)');
    return <Map<String, Object?>>[
      for (final c in classes) <String, Object?>{...c, 'type': 'class'},
      for (final s in students) <String, Object?>{...s, 'type': 'student'},
    ];
  }

  Future<void> restoreItem(String type, int id) async {
    final d = await _db;
    if (type == 'class') {
      await d.transaction((t) async {
        final r = await t.query('classes', columns: ['deleted_at'], where: 'id = ?', whereArgs: [id]);
        if (r.isEmpty) return;
        final ts = r.first['deleted_at'];
        await t.update('classes', {'deleted_at': null}, where: 'id = ?', whereArgs: [id]);
        await t.update('students', {'deleted_at': null}, where: 'class_id = ? AND deleted_at = ?', whereArgs: [id, ts]);
      });
    } else {
      await d.rawUpdate(
          'UPDATE students SET deleted_at = NULL, class_id = CASE WHEN '
          '(SELECT deleted_at FROM classes WHERE classes.id = students.class_id) IS NOT NULL '
          'THEN NULL ELSE class_id END WHERE id = ?',
          [id]);
    }
  }

  Future<void> deleteForever(String type, int id) async {
    final d = await _db;
    if (type == 'class') {
      await d.transaction((t) async {
        await t.delete('students', where: 'class_id = ?', whereArgs: [id]);
        await t.delete('classes', where: 'id = ?', whereArgs: [id]);
      });
    } else {
      await d.delete('students', where: 'id = ?', whereArgs: [id]);
    }
  }

  /// يحذف نهائياً كل ما مر عليه 15 يوماً في المهملات.
  Future<void> purgeExpired() async {
    final d = await _db;
    final cutoff = DateTime.now().subtract(const Duration(days: 15)).toIso8601String();
    await d.transaction((t) async {
      await t.delete('students', where: 'deleted_at IS NOT NULL AND deleted_at < ?', whereArgs: [cutoff]);
      await t.delete('classes', where: 'deleted_at IS NOT NULL AND deleted_at < ?', whereArgs: [cutoff]);
    });
  }

  // ---------- Attendance ----------
  Future<Map<int, int>> attendanceFor(String day) async {
    final rows = await (await _db).query('attendance', where: 'day = ?', whereArgs: [day]);
    return {for (final r in rows) (r['student_id'] as int): (r['status'] as int)};
  }

  Future<void> saveAttendance(String day, Map<int, int> statuses) async {
    final d = await _db;
    await d.transaction((t) async {
      for (final e in statuses.entries) {
        await t.delete('attendance', where: 'day = ? AND student_id = ?', whereArgs: [day, e.key]);
        if (e.value > 0) {
          await t.insert('attendance', {'day': day, 'student_id': e.key, 'status': e.value});
        }
      }
    });
  }

  Future<List<String>> attendanceDays() async {
    final rows = await (await _db).rawQuery('SELECT DISTINCT day FROM attendance ORDER BY day DESC');
    return rows.map((r) => r['day'] as String).toList();
  }

  Future<List<Map<String, Object?>>> dayReport(String day, {int? classId}) async => (await _db).rawQuery(
      'SELECT s.name, c.name AS class_name, a.status FROM attendance a '
      'JOIN students s ON s.id = a.student_id LEFT JOIN classes c ON c.id = s.class_id '
      'WHERE a.day = ? AND (? IS NULL OR s.class_id = ?) ORDER BY s.name',
      [day, classId, classId]);
}
