import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// طبقة التخزين:
/// - accounts.db : قاعدة الحسابات فقط (المستخدمون + الجلسة الحالية).
/// - user_<hash>.db : ملف مستقل لكل حساب يحوي مدرسته وصفوفه وطلابه وسجلاته.
/// لا تُفتح إلا قاعدة الحساب المسجل دخوله، وتُغلق عند تسجيل الخروج.
class Db {
  Db._();
  static final Db I = Db._();

  Database? _accounts;
  Database? _data;

  Future<Database> get _acc async {
    _accounts ??= await openDatabase(
      join(await getDatabasesPath(), 'accounts.db'),
      version: 1,
      onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: (d, _) async {
        await d.execute('CREATE TABLE users(id INTEGER PRIMARY KEY AUTOINCREMENT, display_name TEXT, full_name TEXT, email TEXT UNIQUE NOT NULL, phone TEXT, dial_iso TEXT, password_hash TEXT, salt TEXT, provider TEXT NOT NULL)');
        await d.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)');
      },
    );
    return _accounts!;
  }

  /// قاعدة بيانات الحساب المفتوح حالياً فقط.
  Future<Database> get _db async {
    final d = _data;
    if (d == null) throw StateError('لا توجد جلسة مفتوحة');
    return d;
  }

  static String _fileFor(String email) {
    final h = sha256.convert(utf8.encode(email.trim().toLowerCase())).toString();
    return 'user_${h.substring(0, 40)}.db';
  }

  Future<void> _openData(String email) async {
    await closeData();
    _data = await openDatabase(
      join(await getDatabasesPath(), _fileFor(email)),
      version: 1,
      onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: (d, _) async {
        await d.execute('CREATE TABLE school(id INTEGER PRIMARY KEY CHECK(id = 1), name TEXT, director TEXT, email TEXT, phone TEXT, dial_iso TEXT)');
        await d.execute('CREATE TABLE classes(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT UNIQUE NOT NULL, deleted_at TEXT)');
        await d.execute('CREATE TABLE students(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, class_id INTEGER, deleted_at TEXT, FOREIGN KEY(class_id) REFERENCES classes(id) ON DELETE SET NULL)');
        await d.execute('CREATE TABLE attendance(id INTEGER PRIMARY KEY AUTOINCREMENT, day TEXT NOT NULL, student_id INTEGER NOT NULL, status INTEGER NOT NULL, UNIQUE(day, student_id), FOREIGN KEY(student_id) REFERENCES students(id) ON DELETE CASCADE)');
      },
    );
  }

  Future<void> closeData() async {
    await _data?.close();
    _data = null;
  }

  String _hash(String salt, String pw) => sha256.convert(utf8.encode('$salt:$pw')).toString();
  String _digits(String s) => s.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');
  String _newSalt() => base64Url.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));

  // ---------- Session ----------
  Future<String?> _setting(String k) async {
    final r = await (await _acc).query('settings', where: 'key = ?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['value'] as String?;
  }

  Future<void> _setSetting(String k, String? v) async {
    final a = await _acc;
    if (v == null) {
      await a.delete('settings', where: 'key = ?', whereArgs: [k]);
    } else {
      await a.insert('settings', {'key': k, 'value': v}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<String?> session() => _setting('session');

  /// يُستدعى عند بدء التطبيق: يفتح بيانات الحساب المسجل دخوله فقط.
  Future<String?> openSession() async {
    final e = await session();
    if (e == null) {
      await closeData();
      return null;
    }
    await _openData(e);
    return e;
  }

  /// تسجيل الخروج: يغلق بيانات الحساب ويمسح الجلسة.
  Future<void> logout() async {
    await _setSetting('session', null);
    await closeData();
  }

  // ---------- Accounts ----------
  Future<String?> register({
    required String name,
    required String email,
    required String phone,
    required String dialIso,
    required String password,
  }) async {
    final a = await _acc;
    final mail = email.trim().toLowerCase();
    final exists = await a.query('users', where: 'email = ?', whereArgs: [mail]);
    if (exists.isNotEmpty) return 'هذا البريد مسجل مسبقاً';
    final salt = _newSalt();
    await a.insert('users', {
      'full_name': name.trim(),
      'display_name': name.trim().split(RegExp(r'\s+')).first,
      'email': mail,
      'phone': _digits(phone),
      'dial_iso': dialIso,
      'password_hash': _hash(salt, password),
      'salt': salt,
      'provider': 'password',
    });
    await _openData(mail);
    await _setSetting('session', mail);
    return null;
  }

  Future<bool> login(String email, String password) async {
    final a = await _acc;
    final rows = await a.query('users', where: 'email = ?', whereArgs: [email.trim().toLowerCase()]);
    if (rows.isEmpty || rows.first['password_hash'] == null) return false;
    final r = rows.first;
    if (_hash(r['salt'] as String, password) != r['password_hash']) return false;
    final mail = r['email'] as String;
    await _openData(mail);
    await _setSetting('session', mail);
    return true;
  }

  Future<void> loginWithGoogle(String email, String name) async {
    final a = await _acc;
    final mail = email.trim().toLowerCase();
    final rows = await a.query('users', where: 'email = ?', whereArgs: [mail]);
    if (rows.isEmpty) {
      await a.insert('users', {
        'full_name': name,
        'display_name': name.trim().split(RegExp(r'\s+')).first,
        'email': mail,
        'provider': 'google',
      });
    }
    await _openData(mail);
    await _setSetting('session', mail);
  }

  Future<bool> resetPassword(String email, String phone, String newPassword) async {
    final a = await _acc;
    final rows = await a.query('users', where: 'email = ?', whereArgs: [email.trim().toLowerCase()]);
    if (rows.isEmpty) return false;
    final r = rows.first;
    final given = _digits(phone);
    if (given.isEmpty || _digits((r['phone'] as String?) ?? '') != given) return false;
    final salt = _newSalt();
    await a.update('users', {'password_hash': _hash(salt, newPassword), 'salt': salt, 'provider': 'password'},
        where: 'id = ?', whereArgs: [r['id']]);
    return true;
  }

  Future<Map<String, Object?>?> currentUser() async {
    final e = await session();
    if (e == null) return null;
    final r = await (await _acc).query('users', where: 'email = ?', whereArgs: [e]);
    return r.isEmpty ? null : r.first;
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
    await (await _acc).update(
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
    final a = await _acc;
    final rows = await a.query('users', where: 'email = ?', whereArgs: [e]);
    if (rows.isEmpty || rows.first['password_hash'] == null) return false;
    final r = rows.first;
    if (_hash(r['salt'] as String, oldPw) != r['password_hash']) return false;
    final salt = _newSalt();
    await a.update('users', {'password_hash': _hash(salt, newPw), 'salt': salt},
        where: 'id = ?', whereArgs: [r['id']]);
    return true;
  }

  // ---------- School (بيانات الحساب الحالي فقط) ----------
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

  Future<void> renameStudent(int id, String name) async {
    await (await _db).update('students', {'name': name.trim()}, where: 'id = ?', whereArgs: [id]);
  }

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

  /// يحذف نهائياً ما مر عليه 15 يوماً في مهملات الحساب الحالي فقط.
  Future<void> purgeExpired() async {
    final d = _data;
    if (d == null) return;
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
