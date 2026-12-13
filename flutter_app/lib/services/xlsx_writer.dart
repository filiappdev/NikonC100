import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

sealed class XlsxCell {
  const XlsxCell();
}

class XlsxTextCell extends XlsxCell {
  const XlsxTextCell(this.value, {this.bold = false});
  final String value;
  final bool bold;
}

class XlsxNumberCell extends XlsxCell {
  const XlsxNumberCell(this.value);
  final double value;
}

class XlsxIntCell extends XlsxCell {
  const XlsxIntCell(this.value);
  final int value;
}

class XlsxImageAnchor {
  const XlsxImageAnchor({
    required this.col,
    required this.row,
    required this.widthPx,
    required this.heightPx,
    required this.data,
    this.colOffPx = 4,
    this.rowOffPx = 4,
    this.ext = 'jpg',
  });

  final int col;
  final int row;
  final int widthPx;
  final int heightPx;
  final int colOffPx;
  final int rowOffPx;
  final Uint8List data;
  final String ext;
}

class XlsxSheetInput {
  const XlsxSheetInput({
    required this.name,
    this.headers = const [],
    required this.rows,
    this.colWidths = const [],
    this.rowHeights = const {},
    this.images = const [],
  });

  final String name;
  final List<String> headers;
  final List<List<XlsxCell>> rows;
  final List<double> colWidths;
  final Map<int, double> rowHeights; // 1-based Excel row -> height in pt
  final List<XlsxImageAnchor> images;
}

class XlsxWriter {
  XlsxWriter._();

  static const int _emuPerPx = 9525;

  static Uint8List writeMultiSheetWorkbook(List<XlsxSheetInput> sheets) {
    final archive = Archive();
    final usedExts = <String>{};
    var drawingCount = 0;
    var mediaCount = 0;
    var picIdCounter = 1;

    for (var idx = 0; idx < sheets.length; idx++) {
      final sheet = sheets[idx];
      final sheetNum = idx + 1;
      final hasDrawing = sheet.images.isNotEmpty;

      _addUtf8File(
        archive,
        'xl/worksheets/sheet$sheetNum.xml',
        _buildSheetXml(sheet, hasDrawing),
      );

      if (hasDrawing) {
        drawingCount += 1;
        final drawingNum = drawingCount;
        final mediaNames = <String>[];

        for (final imageAnchor in sheet.images) {
          mediaCount += 1;
          usedExts.add(imageAnchor.ext);
          final fileName = 'image$mediaCount.${imageAnchor.ext}';
          mediaNames.add(fileName);
          archive.addFile(
            ArchiveFile('xl/media/$fileName', imageAnchor.data.length, imageAnchor.data),
          );
        }

        _addUtf8File(
          archive,
          'xl/worksheets/_rels/sheet$sheetNum.xml.rels',
          _buildSheetRelsXml(drawingNum),
        );
        _addUtf8File(
          archive,
          'xl/drawings/drawing$drawingNum.xml',
          _buildDrawingXml(sheet.images, picIdCounter),
        );
        _addUtf8File(
          archive,
          'xl/drawings/_rels/drawing$drawingNum.xml.rels',
          _buildDrawingRelsXml(mediaNames),
        );
        picIdCounter += sheet.images.length;
      }
    }

    _addUtf8File(
      archive,
      '[Content_Types].xml',
      _buildContentTypesXml(sheets.length, drawingCount, usedExts),
    );
    _addUtf8File(archive, '_rels/.rels', _rootRelsXml);
    _addUtf8File(
      archive,
      'xl/workbook.xml',
      _buildWorkbookXml(sheets.map((s) => s.name).toList()),
    );
    _addUtf8File(
      archive,
      'xl/_rels/workbook.xml.rels',
      _buildWorkbookRelsXml(sheets.length),
    );
    _addUtf8File(archive, 'xl/styles.xml', _stylesXml);

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded ?? const []);
  }

  static Uint8List writeWorkbook({
    required String sheetName,
    required List<String> headers,
    required List<List<XlsxCell>> rows,
  }) {
    return writeMultiSheetWorkbook([
      XlsxSheetInput(name: sheetName, headers: headers, rows: rows),
    ]);
  }

  static void _addUtf8File(Archive archive, String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  static const _rootRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''';

  static const _stylesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <fonts count="3">
    <font><sz val="11"/><name val="Calibri"/></font>
    <font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
    <font><b/><sz val="11"/><color rgb="FF1C1917"/><name val="Calibri"/></font>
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
  <cellXfs count="3">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
    <xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>
  </cellXfs>
</styleSheet>''';

  static String _buildContentTypesXml(
    int sheetCount,
    int drawingCount,
    Set<String> usedExts,
  ) {
    final sb = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">')
      ..write('<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>')
      ..write('<Default Extension="xml" ContentType="application/xml"/>');
    if (usedExts.contains('jpg')) {
      sb.write('<Default Extension="jpg" ContentType="image/jpeg"/>');
    }
    if (usedExts.contains('png')) {
      sb.write('<Default Extension="png" ContentType="image/png"/>');
    }
    sb
      ..write('<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>')
      ..write('<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>');
    for (var i = 1; i <= sheetCount; i++) {
      sb.write('<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>');
    }
    for (var d = 1; d <= drawingCount; d++) {
      sb.write('<Override PartName="/xl/drawings/drawing$d.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>');
    }
    sb.write('</Types>');
    return sb.toString();
  }

  static String _buildWorkbookXml(List<String> names) {
    final sb = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>');
    for (var i = 0; i < names.length; i++) {
      final clean = names[i]
          .replaceAll(RegExp(r'[\\/*?:\[\]]'), '_')
          .trim();
      final truncated = clean.length > 31 ? clean.substring(0, 31) : clean;
      final safeName = truncated.isEmpty ? 'Foglio_${i + 1}' : truncated;
      sb.write('<sheet name="${_escapeXml(safeName)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>');
    }
    sb.write('</sheets></workbook>');
    return sb.toString();
  }

  static String _buildWorkbookRelsXml(int sheetCount) {
    final sb = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
    for (var i = 1; i <= sheetCount; i++) {
      sb.write('<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>');
    }
    sb.write('<Relationship Id="rId${sheetCount + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>');
    sb.write('</Relationships>');
    return sb.toString();
  }

  static String _buildSheetXml(XlsxSheetInput sheet, bool hasDrawing) {
    final sb = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">');

    var maxRowLen = 0;
    for (final r in sheet.rows) {
      if (r.length > maxRowLen) maxRowLen = r.length;
    }
    final colCount = sheet.colWidths.isNotEmpty
        ? sheet.colWidths.length
        : (sheet.headers.isNotEmpty ? sheet.headers.length : maxRowLen);

    if (colCount > 0) {
      sb.write('<cols>');
      for (var idx = 0; idx < colCount; idx++) {
        final col = idx + 1;
        final width = idx < sheet.colWidths.length
            ? sheet.colWidths[idx]
            : (idx == 0 ? 6.0 : (idx >= 4 && idx <= 7 ? 18.0 : 22.0));
        sb.write('<col min="$col" max="$col" width="$width" customWidth="1"/>');
      }
      sb.write('</cols>');
    }

    sb.write('<sheetData>');

    var rowOffset = 0;
    if (sheet.headers.isNotEmpty) {
      rowOffset = 1;
      final hHt = sheet.rowHeights[1];
      sb.write(hHt != null ? '<row r="1" ht="$hHt" customHeight="1">' : '<row r="1">');
      for (var cIdx = 0; cIdx < sheet.headers.length; cIdx++) {
        final ref = '${_colLetter(cIdx)}1';
        sb.write('<c r="$ref" s="1" t="inlineStr"><is><t>${_escapeXml(sheet.headers[cIdx])}</t></is></c>');
      }
      sb.write('</row>');
    }

    for (var rIdx = 0; rIdx < sheet.rows.length; rIdx++) {
      final rowNum = rIdx + 1 + rowOffset;
      final ht = sheet.rowHeights[rowNum];
      sb.write(ht != null
          ? '<row r="$rowNum" ht="$ht" customHeight="1">'
          : '<row r="$rowNum">');
      final row = sheet.rows[rIdx];
      for (var cIdx = 0; cIdx < row.length; cIdx++) {
        final ref = '${_colLetter(cIdx)}$rowNum';
        final cell = row[cIdx];
        switch (cell) {
          case XlsxIntCell(:final value):
            sb.write('<c r="$ref"><v>$value</v></c>');
          case XlsxNumberCell(:final value):
            sb.write('<c r="$ref"><v>$value</v></c>');
          case XlsxTextCell(:final value, :final bold):
            if (value.isNotEmpty) {
              final sAttr = bold ? ' s="2"' : '';
              sb.write('<c r="$ref"$sAttr t="inlineStr"><is><t>${_escapeXml(value)}</t></is></c>');
            } else {
              sb.write('<c r="$ref"/>');
            }
        }
      }
      sb.write('</row>');
    }

    sb.write('</sheetData>');
    if (hasDrawing) {
      sb.write('<drawing r:id="rId1"/>');
    }
    sb.write('</worksheet>');
    return sb.toString();
  }

  static String _buildSheetRelsXml(int drawingNum) =>
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing$drawingNum.xml"/>
</Relationships>''';

  static String _buildDrawingXml(List<XlsxImageAnchor> anchors, int startPicId) {
    final sb = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">');

    for (var i = 0; i < anchors.length; i++) {
      final a = anchors[i];
      final picId = startPicId + i;
      final relId = i + 1;
      final colOff = a.colOffPx * _emuPerPx;
      final rowOff = a.rowOffPx * _emuPerPx;
      final cx = (a.widthPx * _emuPerPx).clamp(_emuPerPx, 20000000);
      final cy = (a.heightPx * _emuPerPx).clamp(_emuPerPx, 20000000);
      sb
        ..write('<xdr:oneCellAnchor>')
        ..write('<xdr:from><xdr:col>${a.col}</xdr:col><xdr:colOff>$colOff</xdr:colOff><xdr:row>${a.row}</xdr:row><xdr:rowOff>$rowOff</xdr:rowOff></xdr:from>')
        ..write('<xdr:ext cx="$cx" cy="$cy"/>')
        ..write('<xdr:pic>')
        ..write('<xdr:nvPicPr><xdr:cNvPr id="$picId" name="Picture $picId"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>')
        ..write('<xdr:blipFill><a:blip r:embed="rId$relId"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>')
        ..write('<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr>')
        ..write('</xdr:pic>')
        ..write('<xdr:clientData/>')
        ..write('</xdr:oneCellAnchor>');
    }

    sb.write('</xdr:wsDr>');
    return sb.toString();
  }

  static String _buildDrawingRelsXml(List<String> imagePaths) {
    final sb = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
    for (var i = 0; i < imagePaths.length; i++) {
      sb.write('<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/${imagePaths[i]}"/>');
    }
    sb.write('</Relationships>');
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
