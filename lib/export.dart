import 'dart:io';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart';
import 'package:printing/printing.dart' show PdfGoogleFonts;
import 'package:share_plus/share_plus.dart';
import 'db.dart';
import 'utils.dart';

Future<void> exportPdf(DateTime day, BuildContext context, {int? classId, String? className}) async {
  try {
    final rows = await Db.I.dayReport(dayKey(day), classId: classId);
    if (rows.isEmpty) {
      if (context.mounted) snack(context, 'لا توجد بيانات تحضير لهذا اليوم');
      return;
    }
    final school = await Db.I.getSchool();
    final font = await PdfGoogleFonts.cairoRegular();
    final bold = await PdfGoogleFonts.cairoBold();
    final doc = Document(theme: ThemeData.withFont(base: font, bold: bold));

    // الأعمدة من اليسار إلى اليمين: الحالة، الفصل، اسم الطالب، ثم الرقم في أقصى اليمين
    final data = <List<String>>[
      for (var i = 0; i < rows.length; i++)
        [
          statusLabels[rows[i]['status'] as int] ?? '-',
          (rows[i]['class_name'] as String?) ?? '-',
          rows[i]['name'] as String,
          '${i + 1}',
        ],
    ];

    doc.addPage(MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const EdgeInsets.all(32),
      build: (ctx) => [
        Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تقرير التحضير',
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text('اسم المدرسة: ${school['name'] ?? '-'}', textAlign: TextAlign.right),
              Text('اسم المعلم: ${school['director'] ?? '-'}', textAlign: TextAlign.right),
              if (className != null) Text('الصف: $className', textAlign: TextAlign.right),
              Text('التاريخ الهجري: ${hijriText(day)}', textAlign: TextAlign.right),
              Text('التاريخ الميلادي: ${gregText(day)}', textAlign: TextAlign.right),
              SizedBox(height: 12),
              TableHelper.fromTextArray(
                headers: ['الحالة', 'الفصل', 'اسم الطالب', 'م'],
                data: data,
                headerStyle: TextStyle(fontWeight: FontWeight.bold),
                headerDecoration: const BoxDecoration(color: PdfColors.grey300),
                cellAlignment: Alignment.center,
                cellPadding: const EdgeInsets.all(6),
              ),
            ],
          ),
        ),
      ],
    ));

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/attendance_${dayKey(day)}.pdf');
    await file.writeAsBytes(await doc.save());
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/pdf')],
      subject: 'تقرير الحضور ${gregText(day)}',
    );
  } catch (e) {
    if (context.mounted) snack(context, 'تعذّر إنشاء PDF. تأكد من الإنترنت لأول مرة لتحميل الخط');
  }
}

String _h(Object? v) => (v ?? '').toString().replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

const _statusBg = {1: '#DCFCE7', 2: '#FEE2E2', 3: '#DBEAFE', 4: '#FEF3C7'};
const _statusFg = {1: '#166534', 2: '#991B1B', 3: '#1E40AF', 4: '#92400E'};

/// Excel يفتح جدول HTML بتنسيق الألوان والاتجاه العربي من اليمين.
Future<void> exportExcel(DateTime day, BuildContext context, {int? classId, String? className}) async {
  try {
    final rows = await Db.I.dayReport(dayKey(day), classId: classId);
    if (rows.isEmpty) {
      if (context.mounted) snack(context, 'لا توجد بيانات تحضير لهذا اليوم');
      return;
    }
    final school = await Db.I.getSchool();
    final sb = StringBuffer()
      ..write('<html xmlns:o="urn:schemas-microsoft-com:office:office" '
          'xmlns:x="urn:schemas-microsoft-com:office:excel" xmlns="http://www.w3.org/TR/REC-html40">')
      ..write('<head><meta charset="utf-8"><!--[if gte mso 9]><xml><x:ExcelWorkbook><x:ExcelWorksheets>'
          '<x:ExcelWorksheet><x:Name>التحضير</x:Name><x:WorksheetOptions><x:DisplayRightToLeft/>'
          '</x:WorksheetOptions></x:ExcelWorksheet></x:ExcelWorksheets></x:ExcelWorkbook></xml><![endif]--></head>')
      ..write('<body dir="rtl"><table border="1" style="border-collapse:collapse;font-family:Arial;">')
      ..write('<tr><td colspan="4" style="font-size:16px;font-weight:bold;background:#4F46E5;color:#FFFFFF;">تقرير الحضور</td></tr>')
      ..write('<tr><td colspan="4">اسم المدرسة: ${_h(school['name'])}</td></tr>')
      ..write('<tr><td colspan="4">اسم المعلم: ${_h(school['director'])}</td></tr>');
    if (className != null) sb.write('<tr><td colspan="4">الصف: ${_h(className)}</td></tr>');
    sb
      ..write('<tr><td colspan="4">التاريخ الهجري: ${_h(hijriText(day))} | الميلادي: ${_h(gregText(day))}</td></tr>')
      ..write('<tr style="background:#EEF0FF;font-weight:bold;"><td align="center">م</td>'
          '<td align="center">اسم الطالب</td><td align="center">الفصل</td><td align="center">الحالة</td></tr>');
    for (var i = 0; i < rows.length; i++) {
      final st = rows[i]['status'] as int;
      sb.write('<tr><td align="center">${i + 1}</td>'
          '<td>${_h(rows[i]['name'])}</td>'
          '<td>${_h(rows[i]['class_name'] ?? '-')}</td>'
          '<td align="center" style="background:${_statusBg[st] ?? '#FFFFFF'};'
          'color:${_statusFg[st] ?? '#000000'};font-weight:bold;">${_h(statusLabels[st])}</td></tr>');
    }
    sb.write('</table></body></html>');

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/attendance_${dayKey(day)}.xls');
    await file.writeAsString(sb.toString());
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/vnd.ms-excel')],
      subject: 'تقرير الحضور ${gregText(day)}',
    );
  } catch (e) {
    if (context.mounted) snack(context, 'تعذّر إنشاء ملف Excel');
  }
}

String _csv(Object? v) => '"${(v ?? '').toString().replaceAll('"', '""')}"';

Future<void> exportCsv(DateTime day, BuildContext context, {int? classId}) async {
  try {
    final rows = await Db.I.dayReport(dayKey(day), classId: classId);
    if (rows.isEmpty) {
      if (context.mounted) snack(context, 'لا توجد بيانات تحضير لهذا اليوم');
      return;
    }
    final sb = StringBuffer('\uFEFF');
    sb.writeln('م,اسم الطالب,الفصل,الحالة,التاريخ الهجري,التاريخ الميلادي');
    for (var i = 0; i < rows.length; i++) {
      sb.writeln([
        '${i + 1}',
        _csv(rows[i]['name']),
        _csv(rows[i]['class_name'] ?? '-'),
        _csv(statusLabels[rows[i]['status'] as int] ?? '-'),
        _csv(hijriText(day)),
        _csv(gregText(day)),
      ].join(','));
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/attendance_${dayKey(day)}.csv');
    await file.writeAsString(sb.toString());
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'text/csv')],
      subject: 'تقرير الحضور ${gregText(day)}',
    );
  } catch (e) {
    if (context.mounted) snack(context, 'تعذّر إنشاء ملف CSV');
  }
}
