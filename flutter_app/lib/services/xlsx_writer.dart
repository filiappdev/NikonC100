import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

sealed class XlsxCell {
  const XlsxCell();
}

class XlsxTextCell extends XlsxCell {
  const XlsxTextCell(this.value);
  final String value;
}

class XlsxNumberCell extends XlsxCell {
  const XlsxNumberCell(this.value);
  final double value;
}

class XlsxIntCell extends XlsxCell {
  const XlsxIntCell(this.value);
  final int value;
}

class XlsxWriter {
  XlsxWriter._();

  static Uint8List writeWorkbook({
    required String sheetName,
    required List<String> headers,
    required List<List<XlsxCell>> rows,
  }) {
    final archive = Archive();
    _addUtf8File(archive, '[Content_Types].xml', _contentTypesXml);
    _addUtf8File(archive, '_rels/.rels', _rootRelsXml);
    _addUtf8File(archive, 'xl/workbook.xml', _workbookXml(_escapeXml(sheetName)));
    _addUtf8File(archive, 'xl/_rels/workbook.xml.rels', _workbookRelsXml);
    _addUtf8File(archive, 'xl/styles.xml', _stylesXml);
    _addUtf8File(archive, 'xl/worksheets/sheet1.xml', _sheetXml(headers, rows));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded ?? const []);
  }

  static void _addUtf8File(Archive archive, String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  static const _contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
</Types>''';

  static const _rootRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''';

  static String _workbookXml(String sheetName) => '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="$sheetName" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>''';

  static const _workbookRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''';

  static const _stylesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <fonts count="2">
    <font><sz val="11"/><name val="Calibri"/></font>
    <font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
  </fonts>
  <fills count="3">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FFEA580C"/></patternFill></fill>
  </fills>
  <borders count="1">
    <border><left/><right/><top/><bottom/><diagonal/></border>
  </borders>
  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>
  <cellXfs count="2">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
  </cellXfs>
</styleSheet>''';

  static String _sheetXml(List<String> headers, List<List<XlsxCell>> rows) {
    final sb = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">')
      ..write('<cols>');

    for (var idx = 0; idx < headers.length; idx++) {
      final col = idx + 1;
      final width = idx == 0 ? 6 : (idx >= 4 && idx <= 7 ? 20 : 24);
      sb.write('<col min="$col" max="$col" width="$width" customWidth="1"/>');
    }
    sb.write('</cols><sheetData>');

    sb.write('<row r="1">');
    for (var cIdx = 0; cIdx < headers.length; cIdx++) {
      final ref = '${_colLetter(cIdx)}1';
      sb.write('<c r="$ref" s="1" t="inlineStr"><is><t>${_escapeXml(headers[cIdx])}</t></is></c>');
    }
    sb.write('</row>');

    for (var rIdx = 0; rIdx < rows.length; rIdx++) {
      final rowNum = rIdx + 2;
      final row = rows[rIdx];
      sb.write('<row r="$rowNum">');
      for (var cIdx = 0; cIdx < row.length; cIdx++) {
        final ref = '${_colLetter(cIdx)}$rowNum';
        final cell = row[cIdx];
        switch (cell) {
          case XlsxIntCell(:final value):
            sb.write('<c r="$ref"><v>$value</v></c>');
          case XlsxNumberCell(:final value):
            sb.write('<c r="$ref"><v>$value</v></c>');
          case XlsxTextCell(:final value):
            if (value.isNotEmpty) {
              sb.write('<c r="$ref" t="inlineStr"><is><t>${_escapeXml(value)}</t></is></c>');
            } else {
              sb.write('<c r="$ref"/>');
            }
        }
      }
      sb.write('</row>');
    }

    sb.write('</sheetData></worksheet>');
    return sb.toString();
  }

  static String _colLetter(int index) {
    var n = index + 1;
    final chars = <String>[];
    while (n > 0) {
      final rem = (n - 1) % 26;
      chars.add(String.fromCharCode(65 + rem));
      n = (n - 1) ~/ 26;
    }
    return chars.reversed.join();
  }

  static String _escapeXml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
