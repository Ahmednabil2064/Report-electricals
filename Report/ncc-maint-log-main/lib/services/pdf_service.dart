import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';

class PdfService {
  PdfService._();
  static final PdfService instance = PdfService._();

  static const MethodChannel _shareChannel = MethodChannel('com.cement.maint/share');

  pw.Font? _regularFont;
  pw.Font? _semiBoldFont;
  pw.Font? _boldFont;
  pw.MemoryImage? _logoImage;

  static final PdfColor _primary = PdfColor.fromInt(0xFF1E3A5F);
  static final PdfColor _accent = PdfColor.fromInt(0xFFD97706);
  static final PdfColor _slateLight = PdfColor.fromInt(0xFFF1F5F9);
  static final PdfColor _border = PdfColor.fromInt(0xFFCBD5E1);
  static final PdfColor _muted = PdfColor.fromInt(0xFF64748B);
  static final PdfColor _textDark = PdfColor.fromInt(0xFF0F172A);

  Future<pw.ThemeData> _loadTheme() async {
    if (_regularFont == null) {
      final reg = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
      final semi = await rootBundle.load('assets/fonts/Cairo-SemiBold.ttf');
      final bold = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
      _regularFont = pw.Font.ttf(reg);
      _semiBoldFont = pw.Font.ttf(semi);
      _boldFont = pw.Font.ttf(bold);
    }
    if (_logoImage == null) {
      final logoBytes = await rootBundle.load('assets/images/report_logo.png');
      _logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
    }
    return pw.ThemeData.withFont(
      base: _regularFont!,
      bold: _boldFont!,
      fontFallback: [_semiBoldFont!, _regularFont!],
    );
  }

  pw.TextDirection _pdfDirection(String text) {
    return containsArabic(text) ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  }

  pw.Text _bilingualText(
    String text, {
    double fontSize = 9,
    pw.FontWeight weight = pw.FontWeight.normal,
    PdfColor? color,
    pw.TextAlign? align,
  }) {
    final isAr = containsArabic(text);
    return pw.Text(
      text,
      textDirection: isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      textAlign: align ?? (isAr ? pw.TextAlign.right : pw.TextAlign.left),
      style: pw.TextStyle(
        font: weight == pw.FontWeight.bold ? _boldFont : _regularFont,
        fontSize: fontSize,
        fontWeight: weight,
        color: color ?? _textDark,
        lineSpacing: 1.5,
      ),
    );
  }

  Future<File> _writePdfFile(pw.Document doc, String fileName) async {
    final dir = await getTemporaryDirectory();
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9_\-.]'), '_');
    final file = File(p.join(dir.path, safeName));
    await file.writeAsBytes(await doc.save(), flush: true);
    return file;
  }

  pw.Widget _buildHeader(String title, String subtitle, String badgeText) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _primary,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (_logoImage != null) ...[
            pw.Container(
              width: 54,
              height: 54,
              padding: const pw.EdgeInsets.all(3),
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Image(_logoImage!, fit: pw.BoxFit.contain),
            ),
            pw.SizedBox(width: 12),
          ],
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'REPORT',
                      style: pw.TextStyle(
                        font: _boldFont,
                        fontSize: 8.5,
                        color: PdfColor.fromInt(0xFFFCD34D),
                        letterSpacing: 0.8,
                      ),
                    ),
                    pw.SizedBox(width: 8),
                    pw.Directionality(
                      textDirection: pw.TextDirection.rtl,
                      child: pw.Text(
                        'الشركة الوطنية للأسمنت',
                        style: pw.TextStyle(
                          font: _boldFont,
                          fontSize: 8.5,
                          color: PdfColor.fromInt(0xFFE2E8F0),
                        ),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    font: _boldFont,
                    fontSize: 15,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 1),
                _bilingualText(
                  subtitle,
                  fontSize: 9,
                  color: PdfColor.fromInt(0xFFE2E8F0),
                  align: pw.TextAlign.left,
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: pw.BoxDecoration(
              color: _accent,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Text(
              badgeText,
              style: pw.TextStyle(
                font: _boldFont,
                fontSize: 9.2,
                color: PdfColors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildFooter(pw.Context context) {
    final nowStr = DateTime.now().toString().substring(0, 16);
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _border, width: 0.7)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'National Cement Company (NCC) — Electrical Maintenance • $nowStr',
            style: pw.TextStyle(font: _regularFont, fontSize: 7.5, color: _muted),
          ),
          pw.Text(
            'Page ${context.pageNumber} / ${context.pagesCount}',
            style: pw.TextStyle(font: _boldFont, fontSize: 7.5, color: _muted),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildReportCard(MaintenanceReport r, {bool showDate = false}) {
    final workColor = PdfColor.fromInt(r.workType.colorHex);
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _border, width: 0.8),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: pw.BoxDecoration(
              color: _slateLight,
              borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(5)),
              border: pw.Border(bottom: pw.BorderSide(color: _border, width: 0.6)),
            ),
            child: pw.Row(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: pw.BoxDecoration(
                    color: _primary,
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Text(
                    showDate ? '${r.reportDate} (#${r.dailySeq})' : 'Report #${r.dailySeq}',
                    style: pw.TextStyle(font: _boldFont, fontSize: 8.5, color: PdfColors.white),
                  ),
                ),
                pw.SizedBox(width: 8),
                pw.Expanded(
                  child: pw.Text(
                    '${r.equipmentTag}  —  ${r.equipmentName}',
                    style: pw.TextStyle(font: _boldFont, fontSize: 9.5, color: _textDark),
                  ),
                ),
                pw.SizedBox(width: 6),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: pw.BoxDecoration(
                    color: workColor,
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Text(
                    r.workType.labelEn,
                    style: pw.TextStyle(font: _boldFont, fontSize: 7.5, color: PdfColors.white),
                  ),
                ),
              ],
            ),
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.all(10),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'WORK DETAILS:',
                      style: pw.TextStyle(font: _boldFont, fontSize: 7.5, color: _muted),
                    ),
                    pw.Directionality(
                      textDirection: pw.TextDirection.rtl,
                      child: pw.Text(
                        r.workType.labelAr,
                        style: pw.TextStyle(font: _regularFont, fontSize: 7.5, color: _muted),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 3),
                pw.Directionality(
                  textDirection: _pdfDirection(r.workDetails),
                  child: pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(7),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      border: pw.Border.all(color: PdfColor.fromInt(0xFFE2E8F0), width: 0.6),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: _bilingualText(
                      r.workDetails.isEmpty ? '-' : r.workDetails,
                      fontSize: 9.2,
                    ),
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'SIGNED BY MAINTENANCE STAFF (${r.technicians.length}):',
                  style: pw.TextStyle(font: _boldFont, fontSize: 7.5, color: _muted),
                ),
                pw.SizedBox(height: 3),
                if (r.technicians.isEmpty)
                  pw.Text(
                    'No staff recorded.',
                    style: pw.TextStyle(font: _regularFont, fontSize: 8.5, color: _muted),
                  )
                else
                  pw.Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: r.technicians.map((t) {
                      final titlePart = t.jobTitle.isNotEmpty ? ' (${t.jobTitle})' : '';
                      return pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: pw.BoxDecoration(
                          color: PdfColor.fromInt(0xFFF8FAFC),
                          border: pw.Border.all(color: _border, width: 0.6),
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Text(
                          '[${t.codeNo}] ${t.name}$titlePart',
                          style: pw.TextStyle(font: _regularFont, fontSize: 8, color: _textDark),
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------- 1. DAILY REPORTS PDF --------------------

  Future<File> generateDailyReportPdf({
    required String date,
    required List<MaintenanceReport> reports,
  }) async {
    final theme = await _loadTheme();
    final doc = pw.Document(theme: theme);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        footer: _buildFooter,
        build: (context) => [
          _buildHeader(
            'Daily Maintenance Report',
            'Date: $date   •   Archived Entries: ${reports.length} / 10',
            date,
          ),
          pw.SizedBox(height: 12),
          if (reports.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.all(20),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _border),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Center(
                child: pw.Text(
                  'No maintenance reports recorded on $date.',
                  style: pw.TextStyle(font: _regularFont, fontSize: 11, color: _muted),
                ),
              ),
            )
          else
            ...reports.map((r) => _buildReportCard(r)),
          pw.SizedBox(height: 14),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _signatureBox('Prepared By (Shift In-charge)'),
              pw.SizedBox(width: 24),
              _signatureBox('Section Head (Electrical)'),
            ],
          ),
        ],
      ),
    );

    return _writePdfFile(doc, 'Daily_Maintenance_$date.pdf');
  }

  // -------------------- 2. EQUIPMENT HISTORY PDF --------------------

  Future<File> generateEquipmentHistoryPdf({
    required EquipmentItem equipment,
    required List<MaintenanceReport> reports,
    WorkType? filterWorkType,
  }) async {
    final theme = await _loadTheme();
    final doc = pw.Document(theme: theme);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        footer: _buildFooter,
        build: (context) => [
          _buildHeader(
            'Equipment Maintenance History',
            '${equipment.tag}  —  ${equipment.description}${filterWorkType != null ? "  •  Filter: ${filterWorkType.labelEn}" : ""}',
            '${reports.length} Records',
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: _slateLight,
              border: pw.Border.all(color: _border, width: 0.7),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _specChip('Tag No.', equipment.tag),
                _specChip('Equipment', equipment.description),
                if (equipment.kw.isNotEmpty) _specChip('Power', '${equipment.kw} kW'),
                if (equipment.voltage.isNotEmpty) _specChip('Voltage', '${equipment.voltage} V'),
                if (equipment.amps.isNotEmpty) _specChip('Current', '${equipment.amps} A'),
                if (equipment.rpm.isNotEmpty) _specChip('RPM', equipment.rpm),
                if (equipment.frame.isNotEmpty) _specChip('Frame', equipment.frame),
                if (equipment.make.isNotEmpty) _specChip('Make', equipment.make),
                if (equipment.bearingDe.isNotEmpty) _specChip('DE Bearing', equipment.bearingDe),
                if (equipment.bearingNde.isNotEmpty) _specChip('NDE Bearing', equipment.bearingNde),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          if (reports.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.all(20),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _border),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Center(
                child: pw.Text(
                  'No maintenance reports found for ${equipment.tag}.',
                  style: pw.TextStyle(font: _regularFont, fontSize: 11, color: _muted),
                ),
              ),
            )
          else
            ...reports.map((r) => _buildReportCard(r, showDate: true)),
        ],
      ),
    );

    return _writePdfFile(doc, 'Equipment_History_${equipment.tag}.pdf');
  }

  // -------------------- 3. EMPLOYEE EVALUATION PDF --------------------

  Future<File> generateEmployeeEvaluationPdf({
    required Employee employee,
    required List<MaintenanceReport> reports,
    required List<MaintenanceReport> allEmployeeReports,
    required String periodLabel,
    WorkType? filterWorkType,
    EmployeeEvaluation? evaluation,
  }) async {
    final theme = await _loadTheme();
    final doc = pw.Document(theme: theme);

    final counts = <WorkType, int>{};
    for (final wt in WorkType.values) {
      counts[wt] = 0;
    }
    for (final r in allEmployeeReports) {
      counts[r.workType] = (counts[r.workType] ?? 0) + 1;
    }
    final totalAll = allEmployeeReports.length;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        footer: _buildFooter,
        build: (context) => [
          _buildHeader(
            'Employee Performance Evaluation',
            '${employee.name}  •  Code: ${employee.codeNo}${employee.sapNo.isNotEmpty ? "  •  SAP: ${employee.sapNo}" : ""}',
            '$totalAll Jobs',
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: _slateLight,
              border: pw.Border.all(color: _border, width: 0.7),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      _specChip('Employee Name', employee.name),
                      _specChip('Code No.', employee.codeNo),
                      if (employee.sapNo.isNotEmpty) _specChip('SAP No.', employee.sapNo),
                      if (employee.jobTitle.isNotEmpty) _specChip('Job Title', employee.jobTitle),
                      if (employee.area.isNotEmpty) _specChip('Area / Shift', employee.area),
                      _specChip('Period', periodLabel),
                      if (filterWorkType != null) _specChip('Filtered Work Type', filterWorkType.labelEn),
                    ],
                  ),
                ),
                if (evaluation != null && evaluation.score > 0)
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: pw.BoxDecoration(
                      color: _primary,
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Column(
                      children: [
                        pw.Text(
                          'RATING',
                          style: pw.TextStyle(font: _boldFont, fontSize: 7, color: PdfColors.white),
                        ),
                        pw.Text(
                          '${evaluation.score} / 5',
                          style: pw.TextStyle(
                            font: _boldFont,
                            fontSize: 13,
                            color: PdfColor.fromInt(0xFFFCD34D),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (evaluation != null && evaluation.notes.trim().isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Container(
              padding: const pw.EdgeInsets.all(9),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _accent, width: 0.9),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Text(
                    'SUPERVISOR EVALUATION NOTES',
                    style: pw.TextStyle(font: _boldFont, fontSize: 8, color: _accent),
                  ),
                  pw.SizedBox(height: 3),
                  _bilingualText(evaluation.notes, fontSize: 9),
                ],
              ),
            ),
          ],
          pw.SizedBox(height: 12),
          pw.Text(
            'WORK TYPE BREAKDOWN ($periodLabel)',
            style: pw.TextStyle(font: _boldFont, fontSize: 9, color: _primary),
          ),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _border, width: 0.5),
            columnWidths: const {
              0: pw.FlexColumnWidth(2.6),
              1: pw.FlexColumnWidth(2.1),
              2: pw.FlexColumnWidth(0.7),
              3: pw.FlexColumnWidth(0.8),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: _primary),
                children: [
                  _tableHeaderCell('Work Type (English)', align: pw.TextAlign.left),
                  _tableHeaderCell('Category', align: pw.TextAlign.right),
                  _tableHeaderCell('Count', align: pw.TextAlign.center),
                  _tableHeaderCell('Share %', align: pw.TextAlign.center),
                ],
              ),
              ...WorkType.values.map((wt) {
                final c = counts[wt] ?? 0;
                final pct = totalAll == 0 ? 0.0 : (c / totalAll) * 100.0;
                return pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: pw.Text(
                        wt.labelEn,
                        style: pw.TextStyle(font: _regularFont, fontSize: 8, color: _textDark),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: pw.Directionality(
                        textDirection: pw.TextDirection.rtl,
                        child: pw.Text(
                          wt.labelAr,
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(font: _regularFont, fontSize: 8, color: _textDark),
                        ),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: pw.Text(
                        '$c',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(font: _boldFont, fontSize: 8, color: _textDark),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: pw.Text(
                        '${pct.toStringAsFixed(0)}%',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(font: _regularFont, fontSize: 8, color: _textDark),
                      ),
                    ),
                  ],
                );
              }),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'PARTICIPATED MAINTENANCE REPORTS (${reports.length})',
            style: pw.TextStyle(font: _boldFont, fontSize: 9, color: _primary),
          ),
          pw.SizedBox(height: 6),
          if (reports.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _border),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Center(
                child: pw.Text(
                  'No reports match the selected filters.',
                  style: pw.TextStyle(font: _regularFont, fontSize: 10, color: _muted),
                ),
              ),
            )
          else
            ...reports.map((r) => _buildReportCard(r, showDate: true)),
          pw.SizedBox(height: 14),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _signatureBox('Employee Acknowledgement'),
              pw.SizedBox(width: 24),
              _signatureBox('Section Head / Evaluator'),
            ],
          ),
        ],
      ),
    );

    return _writePdfFile(doc, 'Evaluation_${employee.codeNo}_${employee.name}.pdf');
  }

  pw.Widget _tableHeaderCell(String text, {pw.TextAlign align = pw.TextAlign.left}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(font: _boldFont, fontSize: 8, color: PdfColors.white),
      ),
    );
  }

  pw.Widget _specChip(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label.toUpperCase(),
          style: pw.TextStyle(font: _boldFont, fontSize: 6.5, color: _muted),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(font: _boldFont, fontSize: 8.5, color: _textDark),
        ),
      ],
    );
  }

  pw.Widget _signatureBox(String label) {
    return pw.Expanded(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.SizedBox(height: 24),
          pw.Container(height: 0.7, color: _muted),
          pw.SizedBox(height: 3),
          pw.Text(
            label,
            style: pw.TextStyle(font: _regularFont, fontSize: 8, color: _muted),
          ),
        ],
      ),
    );
  }

  // -------------------- SHARING --------------------

  Future<bool> sharePdfToWhatsApp(File file, {String text = ''}) async {
    try {
      final ok = await _shareChannel.invokeMethod<bool>('sharePdfToWhatsApp', {
        'path': file.path,
        'text': text,
      });
      if (ok == true) return true;
    } catch (_) {
      // Fallback below
    }
    await sharePdfGeneric(file, text: text);
    return false;
  }

  Future<void> sharePdfGeneric(File file, {String text = '', String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        text: text.isEmpty ? null : text,
        subject: subject,
      ),
    );
  }

  Future<bool> openPdf(File file) async {
    try {
      final ok = await _shareChannel.invokeMethod<bool>('openPdf', {
        'path': file.path,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
