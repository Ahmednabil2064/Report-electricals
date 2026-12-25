import 'dart:convert';
import 'dart:io';

import 'package:cement_maintenance_app/models/models.dart';
import 'package:cement_maintenance_app/services/excel_import_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextDirection;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  test('Seed JSON datasets contain expected counts and valid fields', () {
    final eqRaw = File('assets/data/equipment.json').readAsStringSync();
    final eqList = (jsonDecode(eqRaw) as List<dynamic>)
        .map((e) => EquipmentItem.fromMap(e as Map<String, dynamic>))
        .toList();
    expect(eqList.length, 588);
    expect(eqList.any((e) => e.tag == '1111AF1.M01'), isTrue);
    expect(eqList.every((e) => e.tag.isNotEmpty), isTrue);

    final empRaw = File('assets/data/employees.json').readAsStringSync();
    final empList = (jsonDecode(empRaw) as List<dynamic>)
        .map((e) => Employee.fromMap(e as Map<String, dynamic>))
        .toList();
    expect(empList.length, 32);
    expect(empList.first.codeNo, '1157');
    expect(empList.first.name, 'Moad Adnan');
  });

  test('All 9 required work types exist with Arabic and English labels', () {
    expect(WorkType.values.length, 9);
    for (final wt in WorkType.values) {
      expect(wt.labelEn.isNotEmpty, isTrue);
      expect(wt.labelAr.isNotEmpty, isTrue);
    }
  });

  test('Arabic text direction detection works accurately', () {
    expect(detectTextDirection('Replaced DE bearing 6317/C3'), TextDirection.ltr);
    expect(detectTextDirection('تم تغيير البيرنج الامامي للمحرك'), TextDirection.rtl);
    expect(containsArabic('Inspection فحص'), isTrue);
    expect(containsArabic('Motor checked OK'), isFalse);
  });

  test('CSV employee import detects headers accurately', () {
    const csv = 'Code No,SAP No,Name,Job Title,Area\n999,12001,Ali Hassan,Technician,A1\n1000,12002,Omar Said,Engineer,A2\n';
    final rows = ExcelImportService.parseTableBytes(utf8.encode(csv), 'staff.csv');
    final emps = ExcelImportService.extractEmployees(rows);
    expect(emps.length, 2);
    expect(emps[0].codeNo, '999');
    expect(emps[0].sapNo, '12001');
    expect(emps[0].name, 'Ali Hassan');
    expect(emps[0].jobTitle, 'Technician');
  });

  test('Generate Arabic + English PDF with NCC logo and Cairo font for visual check', () async {
    final regData = File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync();
    final boldData = File('assets/fonts/Cairo-Bold.ttf').readAsBytesSync();
    final logoBytes = File('assets/images/ncc_logo.png').readAsBytesSync();
    final regFont = pw.Font.ttf(regData.buffer.asByteData());
    final boldFont = pw.Font.ttf(boldData.buffer.asByteData());
    final logoImage = pw.MemoryImage(logoBytes);

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regFont, bold: boldFont),
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF1E3A5F),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Container(
                    width: 54,
                    height: 54,
                    padding: const pw.EdgeInsets.all(3),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Row(
                          children: [
                            pw.Text(
                              'NATIONAL CEMENT COMPANY (NCC)',
                              style: pw.TextStyle(
                                font: boldFont,
                                fontSize: 8.5,
                                color: PdfColor.fromInt(0xFFFCD34D),
                              ),
                            ),
                            pw.SizedBox(width: 8),
                            pw.Directionality(
                              textDirection: pw.TextDirection.rtl,
                              child: pw.Text(
                                'الشركة الوطنية للأسمنت',
                                style: pw.TextStyle(
                                  font: boldFont,
                                  fontSize: 8.5,
                                  color: PdfColor.fromInt(0xFFE2E8F0),
                                ),
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'Daily Maintenance Report',
                          style: pw.TextStyle(font: boldFont, fontSize: 15, color: PdfColors.white),
                        ),
                        pw.Text(
                          'Date: 2026-12-23   •   Archived Entries: 1 / 10',
                          style: pw.TextStyle(
                            font: regFont,
                            fontSize: 9,
                            color: PdfColor.fromInt(0xFFE2E8F0),
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromInt(0xFFD97706),
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Text(
                      '2026-12-23',
                      style: pw.TextStyle(font: boldFont, fontSize: 9.2, color: PdfColors.white),
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Equipment: 1111AF1.M01 — Apron Feeder Motor (90 kW, 400V)',
              style: pw.TextStyle(font: boldFont, fontSize: 11),
            ),
            pw.SizedBox(height: 6),
            pw.Directionality(
              textDirection: pw.TextDirection.rtl,
              child: pw.Text(
                'تم تغيير البيرنج الامامي 6317/C3 وفحص عزل المحرك وكانت النتيجة سليمة.',
                style: pw.TextStyle(font: regFont, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
    final bytes = await doc.save();
    expect(bytes.length, greaterThan(5000));
    File('/tmp/ncc_header_check.pdf').writeAsBytesSync(bytes);
  });
}
