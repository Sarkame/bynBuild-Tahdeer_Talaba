import 'dart:io';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart';
import 'package:printing/printing.dart' show PdfGoogleFonts;
import 'package:share_plus/share_plus.dart';
import 'db.dart';
import 'utils.dart';

Future<void> exportPdf(DateTime day, BuildContext context) async {
  try {
    final rows = await Db.I.dayReport(dayKey(day));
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
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('تقرير الحضور', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text('اسم المدرسة: ${school['name'] ?? '-'}'),
              Text('اسم المعلم: ${school['director'] ?? '-'}'),
              Text('رقم المعلم: ${phoneLine(school)}'),
              Text('التاريخ الهجري: ${hijriText(day)}'),
              Text('التاريخ الميلادي: ${gregText(day)}'),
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

String _csv(Object? v) => '"${(v ?? '').toString().replaceAll('"', '""')}"';

Future<void> exportCsv(DateTime day, BuildContext context) async {
  try {
    final rows = await Db.I.dayReport(dayKey(day));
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
