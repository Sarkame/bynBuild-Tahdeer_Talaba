import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'db.dart';
import 'export.dart';
import 'utils.dart';

PreferredSizeWidget appBarOf(String title, {List<Widget>? actions}) => AppBar(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      flexibleSpace: Container(decoration: const BoxDecoration(gradient: kGradient)),
      actions: actions,
    );

BoxDecoration cardDeco() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))],
    );

Widget classDropdown({
  required List<Map<String, Object?>> classes,
  required int? value,
  required ValueChanged<int?> onChanged,
  required String allLabel,
}) =>
    DropdownButtonFormField<int?>(
      value: value,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'الفصل', isDense: true),
      items: [
        DropdownMenuItem<int?>(value: null, child: Text(allLabel)),
        ...classes.map((c) => DropdownMenuItem<int?>(value: c['id'] as int, child: Text(c['name'] as String))),
      ],
      onChanged: onChanged,
    );

// ======================= الرئيسية: الصفوف =======================
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Map<String, Object?>? _user;
  List<Map<String, Object?>> _classes = [];
  List<Map<String, Object?>> _students = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await Db.I.classes();
    final s = await Db.I.students();
    final u = await Db.I.currentUser();
    if (!mounted) return;
    setState(() {
      _classes = c;
      _students = s;
      _user = u;
      _loading = false;
    });
  }

  Future<void> _createClass() async {
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const _ClassesSheet());
    _load();
  }

  String _preview(int? classId, int count) {
    final names = _students
        .where((s) => classId == null || s['class_id'] == classId)
        .map((s) => s['name'] as String)
        .take(3)
        .toList();
    if (names.isEmpty) return '$count طالب';
    return '$count طالب: ${names.join('، ')}${count > 3 ? '...' : ''}';
  }

  Widget _welcomeCard() {
    final dn = (_user?['display_name'] as String?)?.trim() ?? '';
    final full = (_user?['full_name'] as String?)?.trim() ?? '';
    final shown = dn.isNotEmpty ? dn : (full.isNotEmpty ? full.split(RegExp(r'\s+')).first : '');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: kGradient, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        const Icon(Icons.waving_hand, color: Colors.amberAccent, size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(shown.isEmpty ? 'مرحباً بك' : 'مرحباً بك أستاذ $shown',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)),
            const Text('ابدأ تحضير طلابك بسهولة', style: TextStyle(color: Colors.white70)),
          ]),
        ),
      ]),
    );
  }

  int _countOf(int? classId) => _students.where((s) => classId == null || s['class_id'] == classId).length;

  void _open(int? classId, String title) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => AttendancePage(classId: classId, title: title)),
      ).then((_) => _load());

  Widget _classCard(int? id, String title, int count) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: cardDeco(),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(gradient: kGradient, borderRadius: BorderRadius.circular(14)),
            child: Icon(id == null ? Icons.groups : Icons.school, color: Colors.white),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          subtitle: Text(_preview(id, count)),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _open(id, title),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return Scaffold(
      appBar: appBarOf('الرئيسية'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        onPressed: _createClass,
        icon: const Icon(Icons.add),
        label: const Text('إنشاء صف'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [ _welcomeCard(), const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(gradient: kGradient, borderRadius: BorderRadius.circular(20)),
                    child: Column(children: [
                      Text(hijriText(today),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
                      Text(gregText(today), style: const TextStyle(color: Colors.white70)),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  const Text('اختر الصف لتحضير طلابه', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  _classCard(null, 'كل الطلاب', _countOf(null)),
                  for (final c in _classes) _classCard(c['id'] as int, c['name'] as String, _countOf(c['id'] as int)),
                  if (_classes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('لا توجد صفوف بعد. أضفها من تبويب الطلاب', textAlign: TextAlign.center),
                    ),
                ],
              ),
            ),
    );
  }
}

// ======================= التحضير لصف محدد أو لكل الطلاب =======================
class AttendancePage extends StatefulWidget {
  final int? classId;
  final String title;
  final DateTime? initialDay;
  const AttendancePage({super.key, this.classId, this.title = 'التحضير اليومي', this.initialDay});
  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  late DateTime _day;
  List<Map<String, Object?>> _students = [];
  Map<int, int> _status = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = widget.initialDay ?? DateTime(now.year, now.month, now.day);
    _load();
  }

  Future<void> _load() async {
    final s = await Db.I.students();
    final a = await Db.I.attendanceFor(dayKey(_day));
    if (!mounted) return;
    setState(() {
      _students = s;
      _status = a;
      _loading = false;
    });
  }

  List<Map<String, Object?>> get _visible =>
      _students.where((s) => widget.classId == null || s['class_id'] == widget.classId).toList();

  String? get _className {
    if (widget.classId == null) return null;
    return widget.title;
  }

  int _count(int st) => _status.values.where((v) => v == st).length;

  bool get _isToday {
    final n = DateTime.now();
    return dayKey(_day) == dayKey(DateTime(n.year, n.month, n.day));
  }

  void _moveDay(int delta) {
    setState(() => _day = _day.add(Duration(days: delta)));
    _load();
  }

  Future<void> _pickDate() async {
    final p = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      locale: const Locale('ar'),
    );
    if (p != null) {
      setState(() => _day = DateTime(p.year, p.month, p.day));
      _load();
    }
  }

  void _set(int id, int st) => setState(() {
        if ((_status[id] ?? 0) == st) {
          _status.remove(id);
        } else {
          _status[id] = st;
        }
      });

  Future<void> _save() async {
    final map = {for (final s in _visible) (s['id'] as int): (_status[s['id'] as int] ?? 0)};
    int c(int st) => map.values.where((v) => v == st).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تأكيد حفظ التحضير'),
        content: Text(
            'حاضر: ${c(1)}\nغائب: ${c(2)}\nمتأخر: ${c(3)}\nمعتذر: ${c(4)}\nغير مسجل: ${c(0)}\n\nهل تريد حفظ هذه الحالات لهذا اليوم؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('مراجعة')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد الحفظ')),
        ],
      ),
    );
    if (ok != true) return;
    await Db.I.saveAttendance(dayKey(_day), map);
    if (mounted) snack(context, 'تم حفظ التحضير بنجاح');
  }

  @override
  Widget build(BuildContext context) {
    final vis = _visible;
    return Scaffold(
      appBar: appBarOf(widget.title, actions: [
        IconButton(
          tooltip: 'تصدير PDF',
          icon: const Icon(Icons.picture_as_pdf_outlined),
          onPressed: () => exportPdf(_day, context, classId: widget.classId, className: _className),
        ),
        IconButton(
          tooltip: 'تصدير Excel',
          icon: const Icon(Icons.table_chart_outlined),
          onPressed: () => exportExcel(_day, context, classId: widget.classId, className: _className),
        ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _dateCard(),
                _statsBar(),
                Expanded(
                  child: vis.isEmpty
                      ? const Center(child: Text('لا يوجد طلاب في هذا الصف'))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                          itemCount: vis.length,
                          itemBuilder: (_, i) => _studentTile(vis[i], i),
                        ),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: _loading || vis.isEmpty ? null : _save,
            icon: const Icon(Icons.task_alt),
            label: const Text('حفظ التحضير'),
          ),
        ),
      ),
    );
  }

  Widget _dateCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(gradient: kGradient, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          IconButton(tooltip: 'اليوم السابق', icon: const Icon(Icons.chevron_right, color: Colors.white), onPressed: () => _moveDay(-1)),
          Expanded(
            child: InkWell(
              onTap: _pickDate,
              child: Column(
                children: [
                  Text(hijriText(_day), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
                  Text(gregText(_day), style: const TextStyle(color: Colors.white70)),
                  if (_isToday)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)),
                      child: const Text('اليوم', style: TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'اليوم التالي',
            icon: Icon(Icons.chevron_left, color: _isToday ? Colors.white30 : Colors.white),
            onPressed: _isToday ? null : () => _moveDay(1),
          ),
        ],
      ),
    );
  }

  Widget _statsBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Row(
        children: [
          for (final st in [1, 2, 3, 4])
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(color: statusColors[st]!.withOpacity(0.12), borderRadius: BorderRadius.circular(14)),
                child: Column(children: [
                  Text('${_count(st)}',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: statusColors[st])),
                  Text(statusLabels[st]!, style: const TextStyle(fontSize: 12)),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _studentTile(Map<String, Object?> s, int index) {
    final id = s['id'] as int;
    final cur = _status[id] ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: cardDeco(),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(gradient: kGradient, shape: BoxShape.circle),
            child: Text('${index + 1}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s['name'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, height: 1.3),
                ),
                if (s['class_name'] != null)
                  Text(s['class_name'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey[600], fontSize: 11)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 184,
            child: Row(
              children: [
                for (final st in [1, 2, 3, 4])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: _statusButton(id, st, cur == st),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusButton(int id, int st, bool selected) {
    final c = statusColors[st]!;
    return GestureDetector(
      onTap: () => _set(id, st),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: selected ? c : c.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
        child: FittedBox(
          child: Text(statusLabels[st]!,
              style: TextStyle(color: selected ? Colors.white : c, fontWeight: FontWeight.bold, fontSize: 12)),
        ),
      ),
    );
  }
}

// ======================= الطلاب =======================
class StudentsPage extends StatefulWidget {
  const StudentsPage({super.key});
  @override
  State<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends State<StudentsPage> {
  List<Map<String, Object?>> _students = [];
  List<Map<String, Object?>> _classes = [];
  String _q = '';
  int? _classFilter;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await Db.I.students();
    final c = await Db.I.classes();
    if (!mounted) return;
    setState(() {
      _students = s;
      _classes = c;
      _loading = false;
    });
  }

  List<Map<String, Object?>> get _vis => _students
      .where((s) =>
          (_classFilter == null || s['class_id'] == _classFilter) &&
          (s['name'] as String).contains(_q.trim()))
      .toList();

  Future<void> _manageClasses() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ClassesSheet(),
    );
    _load();
  }

  Future<void> _addStudents() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BulkAddSheet(classes: _classes),
    );
    if (ok == true) _load();
  }

  Future<void> _edit(int id, String current) async {
    final ctrl = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تعديل اسم الطالب'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'الاسم الصحيح'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
    if (name == null || name.isEmpty || name == current) return;
    await Db.I.renameStudent(id, name);
    _load();
  }

  Future<void> _delete(int id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        content: Text('نقل الطالب "$name" إلى المهملات؟ يمكنك استعادته خلال 15 يوماً.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('نقل')),
        ],
      ),
    );
    if (ok == true) {
      await Db.I.deleteStudent(id);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vis = _vis;
    return Scaffold(
      appBar: appBarOf('الطلاب (${_students.length})', actions: [
        IconButton(tooltip: 'إدارة الصفوف', icon: const Icon(Icons.class_outlined), onPressed: _manageClasses),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        onPressed: _addStudents,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('إضافة طلاب'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'بحث بالاسم...'),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: classDropdown(
                    classes: _classes,
                    value: _classFilter,
                    onChanged: (v) => setState(() => _classFilter = v),
                    allLabel: 'كل الصفوف',
                  ),
                ),
                Expanded(
                  child: vis.isEmpty
                      ? const Center(child: Text('لا يوجد طلاب مطابقون'))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                          itemCount: vis.length,
                          itemBuilder: (_, i) {
                            final s = vis[i];
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              decoration: cardDeco(),
                              child: ListTile(
                                leading: Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(gradient: kGradient, shape: BoxShape.circle),
                                  child: Text('${i + 1}', style: const TextStyle(color: Colors.white)),
                                ),
                                title: Text(s['name'] as String),
                                onTap: () => _edit(s['id'] as int, s['name'] as String),
                                subtitle: Text((s['class_name'] as String?) ?? 'بدون صف'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                                  onPressed: () => _delete(s['id'] as int, s['name'] as String),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class _ClassesSheet extends StatefulWidget {
  const _ClassesSheet();
  @override
  State<_ClassesSheet> createState() => _ClassesSheetState();
}

class _ClassesSheetState extends State<_ClassesSheet> {
  final _ctrl = TextEditingController();
  List<Map<String, Object?>> _classes = [];
  Map<int, int> _counts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await Db.I.classes();
    final s = await Db.I.students();
    final counts = <int, int>{};
    for (final st in s) {
      final id = st['class_id'];
      if (id is int) counts[id] = (counts[id] ?? 0) + 1;
    }
    if (!mounted) return;
    setState(() {
      _classes = c;
      _counts = counts;
    });
  }

  Future<void> _create(String name) async {
    final n = name.trim();
    if (n.isEmpty) return;
    final ok = await Db.I.addClass(n);
    if (!mounted) return;
    if (!ok) {
      snack(context, '"$n" موجود أو في المهملات');
      return;
    }
    _ctrl.clear();
    _load();
  }

  Future<void> _remove(int id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        content: Text('نقل الصف "$name" وجميع طلابه إلى المهملات؟ يمكنك استعادته خلال 15 يوماً.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('نقل')),
        ],
      ),
    );
    if (ok == true) {
      await Db.I.deleteClass(id);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('إنشاء الصفوف', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            const Text('إنشاء سريع', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final g in presetGrades) ActionChip(label: Text(g), onPressed: () => _create(g))],
            ),
            const SizedBox(height: 16),
            const Text('صف خاص باسم', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(
              controller: _ctrl,
              decoration: const InputDecoration(hintText: 'اكتب اسم الصف، مثال: صف الموهوبين'),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => _create(_ctrl.text),
              icon: const Icon(Icons.add),
              label: const Text('إنشاء صف جديد'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                minimumSize: const Size.fromHeight(50),
              ),
            ),
            const SizedBox(height: 16),
            const Text('الصفوف الحالية', style: TextStyle(fontWeight: FontWeight.bold)),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: _classes.isEmpty
                  ? const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد صفوف بعد'))
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final c in _classes)
                          ListTile(
                            leading: const Icon(Icons.class_outlined),
                            title: Text(c['name'] as String),
                            subtitle: Text('${_counts[c['id'] as int] ?? 0} طالب'),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.red),
                              onPressed: () => _remove(c['id'] as int, c['name'] as String),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BulkAddSheet extends StatefulWidget {
  final List<Map<String, Object?>> classes;
  const _BulkAddSheet({required this.classes});
  @override
  State<_BulkAddSheet> createState() => _BulkAddSheetState();
}

class _BulkAddSheetState extends State<_BulkAddSheet> {
  final _ctrl = TextEditingController();
  int? _cls;

  Future<void> _save() async {
    final names = _ctrl.text
        .split(RegExp(r'[\n,،;]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    if (names.isEmpty) {
      snack(context, 'اكتب اسم طالب واحد على الأقل');
      return;
    }
    await Db.I.addStudents(names, _cls);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('إضافة طلاب دفعة واحدة', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _ctrl,
              minLines: 6,
              maxLines: 12,
              decoration: const InputDecoration(hintText: 'كل اسم في سطر أو مفصولاً بفاصلة'),
            ),
            const SizedBox(height: 8),
            classDropdown(
              classes: widget.classes,
              value: _cls,
              onChanged: (v) => setState(() => _cls = v),
              allLabel: 'بدون صف',
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _save, child: const Text('حفظ الطلاب')),
          ],
        ),
      ),
    );
  }
}

// ======================= الأرشيف =======================
class ArchivePage extends StatefulWidget {
  const ArchivePage({super.key});
  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  List<String> _days = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await Db.I.attendanceDays();
    if (!mounted) return;
    setState(() {
      _days = d;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBarOf('الأرشيف'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _days.isEmpty
              ? const Center(child: Text('لا توجد سجلات تحضير بعد'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _days.length,
                  itemBuilder: (_, i) {
                    final d = DateTime.parse(_days[i]);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: cardDeco(),
                      child: ListTile(
                        leading: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(gradient: kGradient, shape: BoxShape.circle),
                          child: Text('${d.day}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                        title: Text(hijriText(d)),
                        subtitle: Text(gregText(d)),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) {
                            if (v == 'pdf') {
                              exportPdf(d, context);
                            } else if (v == 'excel') {
                              exportExcel(d, context);
                            } else {
                              exportCsv(d, context);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'pdf', child: Text('تصدير PDF')),
                            PopupMenuItem(value: 'excel', child: Text('تصدير Excel')),
                            PopupMenuItem(value: 'csv', child: Text('تصدير CSV')),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => AttendancePage(title: 'تحضير ${gregText(d)}', initialDay: d)),
                        ).then((_) => _load()),
                      ),
                    );
                  },
                ),
    );
  }
}

// ======================= المهملات =======================
class TrashPage extends StatefulWidget {
  const TrashPage({super.key});
  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  List<Map<String, Object?>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.I.trashItems();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  int _daysLeft(String ts) {
    final left = 15 - DateTime.now().difference(DateTime.parse(ts)).inDays;
    return left < 0 ? 0 : left;
  }

  Future<void> _restore(Map<String, Object?> it) async {
    await Db.I.restoreItem(it['type'] as String, it['id'] as int);
    if (mounted) snack(context, 'تمت الاستعادة');
    _load();
  }

  Future<void> _forever(Map<String, Object?> it) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        content: const Text('سيتم الحذف نهائياً ولا يمكن التراجع عنه. هل تريد المتابعة؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف نهائي')),
        ],
      ),
    );
    if (ok == true) {
      await Db.I.deleteForever(it['type'] as String, it['id'] as int);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBarOf('المهملات'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(child: Text('المهملات فارغة'))
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: const Color(0xFFFFF7E6), borderRadius: BorderRadius.circular(14)),
                      child: const Text('تُحذف العناصر نهائياً بعد 15 يوماً من نقلها إلى المهملات.'),
                    ),
                    const SizedBox(height: 10),
                    for (final it in _items)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: cardDeco(),
                        child: ListTile(
                          leading: Icon(it['type'] == 'class' ? Icons.school : Icons.person,
                              color: kPrimary),
                          title: Text(it['name'] as String),
                          subtitle: Text(it['type'] == 'class'
                              ? 'صف • ${it['count']} طالب • متبقي ${_daysLeft(it['deleted_at'] as String)} يوم'
                              : 'طالب${it['class_name'] != null ? ' • ${it['class_name']}' : ''} • متبقي ${_daysLeft(it['deleted_at'] as String)} يوم'),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(tooltip: 'استعادة', icon: const Icon(Icons.restore, color: Colors.green), onPressed: () => _restore(it)),
                            IconButton(tooltip: 'حذف نهائي', icon: const Icon(Icons.delete_forever, color: Colors.red), onPressed: () => _forever(it)),
                          ]),
                        ),
                      ),
                  ],
                ),
    );
  }
}

// ======================= الإعدادات =======================
class SettingsPage extends StatefulWidget {
  final String email;
  final VoidCallback onLogout;
  const SettingsPage({super.key, required this.email, required this.onLogout});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _name = TextEditingController();
  final _director = TextEditingController();
  final _mail = TextEditingController();
  final _phone = TextEditingController();
  String _iso = 'ET';
  String _userName = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await Db.I.getSchool();
    final u = await Db.I.currentUser();
    _name.text = (s['name'] as String?) ?? '';
    _director.text = (s['director'] as String?) ?? '';
    _mail.text = (s['email'] as String?) ?? '';
    _phone.text = (s['phone'] as String?) ?? '';
    _iso = (s['dial_iso'] as String?) ?? 'ET';
    _userName = (u?['full_name'] as String?) ?? '';
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    final mail = _mail.text.trim();
    if (mail.isNotEmpty && !RegExp(r'^[\w.+-]+@[\w-]+\.[\w.]+$').hasMatch(mail)) {
      snack(context, 'البريد الإلكتروني للمدرسة غير صحيح');
      return;
    }
    final dial = countries.firstWhere((c) => c[0] == _iso, orElse: () => ['', '', '']).elementAt(2);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تأكيد حفظ بيانات المدرسة'),
        content: Text('المدرسة: ${_name.text.trim()}\nالمعلم: ${_director.text.trim()}\nالهاتف: $dial ${_phone.text.trim()}\n\nهل تريد الحفظ؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('مراجعة')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد')),
        ],
      ),
    );
    if (ok != true) return;
    await Db.I.saveSchool({
      'name': _name.text.trim(),
      'director': _director.text.trim(),
      'email': mail,
      'phone': _phone.text.trim(),
      'dial_iso': _iso,
    });
    if (mounted) snack(context, 'تم حفظ بيانات المدرسة');
  }

  Widget _profileTile(BuildContext context) => Container(
        decoration: cardDeco(),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: const BoxDecoration(gradient: kGradient, shape: BoxShape.circle),
            child: Text(_userName.isEmpty ? '?' : _userName.substring(0, 1),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
          ),
          title: Text(_userName.isEmpty ? 'الملف الشخصي' : _userName, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: const Text('تعديل البيانات وكلمة المرور'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfilePage()));
            _load();
          },
        ),
      );

  Future<void> _contact() async {
    final ok = await launchUrl(Uri.parse('https://wa.me/251925399360'), mode: LaunchMode.externalApplication);
    if (!ok && mounted) snack(context, 'تعذّر فتح واتساب');
  }

  @override
  Widget build(BuildContext context) {
    final countryList = sortedCountries();
    return Scaffold(
      appBar: appBarOf('الإعدادات'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _profileTile(context),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(gradient: kGradient, borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    const Icon(Icons.account_circle, color: Colors.white, size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_userName.isEmpty ? 'حسابي' : _userName,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        Text(widget.email, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ]),
                    ),
                    TextButton.icon(
                      onPressed: widget.onLogout,
                      icon: const Icon(Icons.logout, color: Colors.white),
                      label: const Text('خروج', style: TextStyle(color: Colors.white)),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: cardDeco(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('ملف المدرسة', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم المدرسة')),
                      const SizedBox(height: 10),
                      TextField(controller: _director, decoration: const InputDecoration(labelText: 'اسم المعلم')),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _mail,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'البريد الإلكتروني للمدرسة'),
                      ),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          flex: 5,
                          child: DropdownButtonFormField<String>(
                            value: _iso,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'مفتاح الدولة'),
                            items: countryList
                                .map((c) => DropdownMenuItem<String>(
                                      value: c[0],
                                      child: Text('${c[1]} (${c[2]})', overflow: TextOverflow.ellipsis),
                                    ))
                                .toList(),
                            onChanged: (v) => setState(() => _iso = v ?? 'ET'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 4,
                          child: TextField(
                            controller: _phone,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(labelText: 'رقم الهاتف'),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: _save,
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('حفظ بيانات المدرسة'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: cardDeco(),
                  child: ListTile(
                    leading: const Icon(Icons.delete_sweep_outlined, color: kPrimary),
                    title: const Text('المهملات'),
                    subtitle: const Text('استعادة أو حذف نهائي خلال 15 يوماً'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TrashPage())),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _contact,
                  icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
                  label: const Text('اتصل بنا للاستفسارات'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 24),
                telegramCard(context),
                const SizedBox(height: 12),
                const Center(
                  child: Text('إصدار التطبيق: $kAppVersion', style: TextStyle(color: Colors.grey, fontSize: 12)),
                ),
              ],
            ),
    );
  }
}


// ======================= تيليجرام =======================
Widget telegramCard(BuildContext context) => InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => openTelegram(context),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF2AABEE), Color(0xFF229ED9)]),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: const Color(0xFF229ED9).withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 6))],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
              child: const Icon(Icons.send_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('انضم إلى قناتنا على تيليجرام', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  Text('كل جديد في التطبيق والتحديثات', style: TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_left, color: Colors.white),
          ],
        ),
      ),
    );

Future<void> openTelegram(BuildContext context) async {
  if (kTelegramUrl.isEmpty) {
    snack(context, 'رابط القناة لم يُضف بعد');
    return;
  }
  final ok = await launchUrl(Uri.parse(kTelegramUrl), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) snack(context, 'تعذّر فتح تيليجرام');
}


// ======================= الملف الشخصي =======================
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _display = TextEditingController();
  final _phone = TextEditingController();
  final _oldPass = TextEditingController();
  final _newPass = TextEditingController();
  String _email = '';
  String _iso = 'ET';
  String _provider = 'password';
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final u = await Db.I.currentUser();
    if (!mounted) return;
    setState(() {
      _email = (u?['email'] as String?) ?? '';
      _name.text = (u?['full_name'] as String?) ?? '';
      _display.text = (u?['display_name'] as String?) ?? '';
      _phone.text = (u?['phone'] as String?) ?? '';
      _iso = (u?['dial_iso'] as String?) ?? 'ET';
      _provider = (u?['provider'] as String?) ?? 'password';
      _loading = false;
    });
  }

  Future<void> _saveProfile() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    await Db.I.updateProfile(
      name: _name.text,
      displayName: _display.text,
      phone: _phone.text,
      dialIso: _iso,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    snack(context, 'تم حفظ الملف الشخصي');
  }

  Future<void> _changePassword() async {
    if (_newPass.text.length < 6) {
      snack(context, 'كلمة المرور الجديدة 6 أحرف على الأقل');
      return;
    }
    final ok = await Db.I.changePassword(_oldPass.text, _newPass.text);
    if (!mounted) return;
    if (ok) {
      _oldPass.clear();
      _newPass.clear();
      snack(context, 'تم تغيير كلمة المرور');
    } else {
      snack(context, 'كلمة المرور الحالية غير صحيحة');
    }
  }

  @override
  Widget build(BuildContext context) {
    final countryList = sortedCountries();
    return Scaffold(
      appBar: appBarOf('الملف الشخصي'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: cardDeco(),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _name,
                          decoration: const InputDecoration(labelText: 'الاسم الثلاثي'),
                          validator: (v) => (v ?? '').trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).length >= 3
                              ? null
                              : 'اكتب الاسم الثلاثي',
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _display,
                          decoration: const InputDecoration(
                            labelText: 'الاسم الذي يظهر في الترحيب',
                            hintText: 'مثال: أستاذ أحمد',
                          ),
                        ),
                        const SizedBox(height: 12),
                        InputDecorator(
                          decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
                          child: Text(_email),
                        ),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            flex: 5,
                            child: DropdownButtonFormField<String>(
                              value: _iso,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'مفتاح الدولة'),
                              items: countryList
                                  .map((c) => DropdownMenuItem<String>(
                                        value: c[0],
                                        child: Text('${c[1]} (${c[2]})', overflow: TextOverflow.ellipsis),
                                      ))
                                  .toList(),
                              onChanged: (v) => setState(() => _iso = v ?? 'ET'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 4,
                            child: TextFormField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(labelText: 'رقم الهاتف'),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _saving ? null : _saveProfile,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('حفظ التعديلات'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (_provider == 'password')
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDeco(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('تغيير كلمة المرور', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _oldPass,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: 'كلمة المرور الحالية'),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _newPass,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _changePassword,
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                          child: const Text('تغيير كلمة المرور'),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDeco(),
                    child: const Text('حسابك مرتبط بحساب Google، ولا توجد كلمة مرور لتغييرها.'),
                  ),
              ],
            ),
    );
  }
}
