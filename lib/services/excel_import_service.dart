import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../models/models.dart';

class ExcelImportService {
  /// Reads rows (list of string cells) from either an .xlsx or .csv file.
  static List<List<String>> parseTableBytes(Uint8List bytes, String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.xlsx')) {
      return _parseXlsx(bytes);
    }
    return _parseCsv(bytes);
  }

  static List<List<String>> _parseCsv(Uint8List bytes) {
    String text;
    try {
      text = utf8.decode(bytes);
    } catch (_) {
      text = latin1.decode(bytes);
    }
    // Strip UTF-8 BOM if present
    if (text.startsWith('\uFEFF')) {
      text = text.substring(1);
    }
    final rows = <List<String>>[];
    final lines = const LineSplitter().convert(text);
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      rows.add(_splitCsvLine(line));
    }
    return rows;
  }

  static List<String> _splitCsvLine(String line) {
    // Support comma or semicolon delimiter
    final delim = line.contains(';') && !line.contains(',') ? ';' : ',';
    final result = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == delim && !inQuotes) {
        result.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    result.add(buf.toString().trim());
    return result;
  }

  static List<List<String>> _parseXlsx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    ArchiveFile? findEntry(String path) {
      for (final f in archive) {
        if (f.name.replaceAll('\\', '/').toLowerCase() == path.toLowerCase()) {
          return f;
        }
      }
      return null;
    }

    String readEntryString(ArchiveFile f) {
      return utf8.decode(f.content, allowMalformed: true);
    }

    final sharedStrings = <String>[];
    final ssFile = findEntry('xl/sharedStrings.xml');
    if (ssFile != null) {
      final doc = XmlDocument.parse(readEntryString(ssFile));
      for (final si in doc.findAllElements('si')) {
        final buf = StringBuffer();
        for (final t in si.findAllElements('t')) {
          buf.write(t.innerText);
        }
        sharedStrings.add(buf.toString());
      }
    }

    // Pick first worksheet
    ArchiveFile? sheetFile = findEntry('xl/worksheets/sheet1.xml');
    if (sheetFile == null) {
      for (final f in archive) {
        final n = f.name.replaceAll('\\', '/').toLowerCase();
        if (n.startsWith('xl/worksheets/sheet') && n.endsWith('.xml')) {
          sheetFile = f;
          break;
        }
      }
    }
    if (sheetFile == null) return [];

    final doc = XmlDocument.parse(readEntryString(sheetFile));
    final rows = <List<String>>[];

    for (final rowEl in doc.findAllElements('row')) {
      final cellMap = <int, String>{};
      var maxCol = -1;
      for (final c in rowEl.findElements('c')) {
        final ref = c.getAttribute('r') ?? '';
        final colIdx = _columnIndexFromRef(ref);
        if (colIdx > maxCol) maxCol = colIdx;

        final type = c.getAttribute('t') ?? '';
        String val = '';
        if (type == 's') {
          final vEl = c.findElements('v').firstOrNull;
          final idx = int.tryParse(vEl?.innerText ?? '');
          if (idx != null && idx >= 0 && idx < sharedStrings.length) {
            val = sharedStrings[idx];
          }
        } else if (type == 'inlineStr') {
          final buf = StringBuffer();
          for (final t in c.findAllElements('t')) {
            buf.write(t.innerText);
          }
          val = buf.toString();
        } else {
          final vEl = c.findElements('v').firstOrNull;
          val = vEl?.innerText ?? '';
        }
        cellMap[colIdx] = val.trim();
      }
      if (maxCol >= 0) {
        final row = List<String>.generate(maxCol + 1, (i) => cellMap[i] ?? '');
        if (row.any((e) => e.isNotEmpty)) {
          rows.add(row);
        }
      }
    }
    return rows;
  }

  static int _columnIndexFromRef(String ref) {
    final m = RegExp(r'^([A-Za-z]+)').firstMatch(ref);
    if (m == null) return 0;
    final letters = m.group(1)!.toUpperCase();
    var idx = 0;
    for (final code in letters.codeUnits) {
      idx = idx * 26 + (code - 64);
    }
    return idx - 1;
  }

  static String _cell(List<String> row, int idx) {
    if (idx < 0 || idx >= row.length) return '';
    return row[idx].trim();
  }

  /// Smartly extracts Employee list from Excel/CSV rows.
  /// Matches headers like Code / Code No / Emp Code / Sap / Name / Title / Job / Role / Area.
  static List<Employee> extractEmployees(List<List<String>> rows) {
    if (rows.isEmpty) return [];

    var headerRowIdx = -1;
    var codeIdx = -1;
    var sapIdx = -1;
    var nameIdx = -1;
    var titleIdx = -1;
    var areaIdx = -1;

    for (var r = 0; r < rows.length && r < 10; r++) {
      final row = rows[r];
      var foundName = -1;
      var foundCode = -1;
      var foundSap = -1;
      var foundTitle = -1;
      var foundArea = -1;
      for (var c = 0; c < row.length; c++) {
        final h = row[c].toLowerCase().trim();
        if (h.isEmpty) continue;
        if (h.contains('sap')) {
          foundSap = c;
        } else if (h.contains('code') || h.contains('كود') || h.contains('رقم الوظيفي') || h == 'emp id' || h == 'id') {
          foundCode = c;
        } else if (h.contains('name') || h.contains('اسم')) {
          foundName = c;
        } else if (h.contains('title') || h.contains('job') || h.contains('role') || h.contains('position') || h.contains('مسمى') || h.contains('وظيف')) {
          foundTitle = c;
        } else if (h.contains('area') || h.contains('shift') || h.contains('dept') || h.contains('section') || h.contains('منطق')) {
          foundArea = c;
        }
      }
      if (foundName >= 0 && (foundCode >= 0 || foundSap >= 0)) {
        headerRowIdx = r;
        codeIdx = foundCode;
        sapIdx = foundSap;
        nameIdx = foundName;
        titleIdx = foundTitle;
        areaIdx = foundArea;
        break;
      }
    }

    // Fallback positional mapping: code, name, jobTitle, sapNo, area
    if (headerRowIdx < 0) {
      headerRowIdx = 0;
      codeIdx = 0;
      nameIdx = 1;
      titleIdx = 2;
      sapIdx = 3;
      areaIdx = 4;
      // If first row looks like a header without keywords, skip it
      final first = rows.first.map((e) => e.toLowerCase()).join(' ');
      if (!first.contains('code') && !first.contains('name') && !first.contains('كود')) {
        headerRowIdx = -1;
      }
    }

    final result = <Employee>[];
    for (var r = headerRowIdx + 1; r < rows.length; r++) {
      final row = rows[r];
      var code = _cell(row, codeIdx);
      final sap = _cell(row, sapIdx);
      final name = _cell(row, nameIdx);
      var title = _cell(row, titleIdx);
      final area = _cell(row, areaIdx);

      // Clean floating point ".0" from numeric Excel codes
      code = code.replaceAll(RegExp(r'\.0+$'), '');
      final cleanSap = sap.replaceAll(RegExp(r'\.0+$'), '');
      if (code.isEmpty && cleanSap.isNotEmpty) {
        code = cleanSap;
      }
      if (code.isEmpty || name.isEmpty) continue;

      // Skip obvious header repeats or area separator rows
      final lowName = name.toLowerCase();
      if (lowName.startsWith('area -') || lowName == 'name') continue;

      result.add(
        Employee(
          codeNo: code,
          sapNo: cleanSap,
          name: name,
          jobTitle: title,
          area: area,
        ),
      );
    }
    return result;
  }

  /// Smartly extracts Equipment list from Excel/CSV rows.
  static List<EquipmentItem> extractEquipment(List<List<String>> rows) {
    if (rows.isEmpty) return [];

    var headerRowIdx = -1;
    var tagIdx = -1;
    var descIdx = -1;
    var kwIdx = -1;
    var rpmIdx = -1;
    var voltIdx = -1;
    var ampsIdx = -1;
    var frameIdx = -1;
    var makeIdx = -1;
    var deIdx = -1;
    var ndeIdx = -1;

    for (var r = 0; r < rows.length && r < 10; r++) {
      final row = rows[r];
      var fTag = -1;
      var fDesc = -1;
      for (var c = 0; c < row.length; c++) {
        final h = row[c].toLowerCase().trim();
        if (h.contains('tag')) {
          fTag = c;
        } else if (h.contains('desc') || h.contains('equipment name') || h == 'name' || h.contains('اسم المعد')) {
          fDesc = c;
        } else if (h == 'kw' || h.contains('power')) {
          kwIdx = c;
        } else if (h == 'rpm' || h.contains('speed')) {
          rpmIdx = c;
        } else if (h == 'v' || h.contains('volt')) {
          voltIdx = c;
        } else if (h == 'a' || h.contains('amp')) {
          ampsIdx = c;
        } else if (h.contains('frame')) {
          frameIdx = c;
        } else if (h.contains('make') || h.contains('brand')) {
          makeIdx = c;
        } else if (h == 'de' || h.contains('bearing de')) {
          deIdx = c;
        } else if (h == 'nde' || h.contains('bearing nde')) {
          ndeIdx = c;
        }
      }
      if (fTag >= 0) {
        headerRowIdx = r;
        tagIdx = fTag;
        descIdx = fDesc >= 0 ? fDesc : fTag + 1;
        break;
      }
    }

    if (headerRowIdx < 0) {
      tagIdx = 0;
      descIdx = 1;
      kwIdx = 2;
      voltIdx = 3;
      rpmIdx = 4;
      makeIdx = 5;
    }

    final result = <EquipmentItem>[];
    for (var r = headerRowIdx + 1; r < rows.length; r++) {
      final row = rows[r];
      final tag = _cell(row, tagIdx);
      if (tag.isEmpty || tag.toLowerCase() == 'motor tag' || tag.toLowerCase() == 'tag') {
        continue;
      }
      result.add(
        EquipmentItem(
          tag: tag,
          description: _cell(row, descIdx),
          kw: _cell(row, kwIdx),
          rpm: _cell(row, rpmIdx),
          voltage: _cell(row, voltIdx),
          amps: _cell(row, ampsIdx),
          frame: _cell(row, frameIdx),
          make: _cell(row, makeIdx),
          bearingDe: _cell(row, deIdx),
          bearingNde: _cell(row, ndeIdx),
        ),
      );
    }
    return result;
  }
}
