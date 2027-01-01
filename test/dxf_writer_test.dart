import 'package:flutter_test/flutter_test.dart';
import 'package:rilievo_nikon_c100/models/survey_models.dart';
import 'package:rilievo_nikon_c100/services/dxf_writer.dart';
import 'package:rilievo_nikon_c100/services/survey_geometry.dart';

void main() {
  test('buildSurveyDxfString produces strict AutoCAD R12 AC1009 CRLF DXF', () {
    const stations = [
      SurveyStation(name: 'ST1\nPrincipale', height: '1.50'),
    ];
    const points = [
      SurveyPoint(
        id: 1,
        timestampMillis: 1000,
        fromPoint: 'ST1',
        toPoint: '   ',
        vd: '0.25',
        hd: '12.3456',
        ha: '100.0',
        prismHeight: '1.30',
      ),
    ];

    final geometry = computeSurveyGeometry(points, stations);
    final dxf = buildSurveyDxfString(geometry);

    // Must use CRLF exclusively (no bare LF)
    expect(dxf.contains('\r\n'), isTrue);
    expect(dxf.replaceAll('\r\n', '').contains('\n'), isFalse);

    // Must end with 0\r\nEOF\r\n
    expect(dxf.endsWith('0\r\nEOF\r\n'), isTrue);

    // Exact minimal HEADER and LAYER table structure
    expect(
      dxf,
      startsWith(
        '0\r\nSECTION\r\n2\r\nHEADER\r\n9\r\n\$ACADVER\r\n1\r\nAC1009\r\n0\r\nENDSEC\r\n'
        '0\r\nSECTION\r\n2\r\nTABLES\r\n0\r\nTABLE\r\n2\r\nLAYER\r\n70\r\n6\r\n',
      ),
    );

    // Forbidden R2000+ tags/entities must never appear
    expect(dxf.contains(r'$INSUNITS'), isFalse);
    expect(dxf.contains('LWPOLYLINE'), isFalse);
    expect(dxf.contains('AcDb'), isFalse);

    // Every group code / value pair is properly aligned and numeric codes have no spaces
    final lines = dxf.substring(0, dxf.length - 2).split('\r\n');
    expect(lines.length.isEven, isTrue);
    for (var i = 0; i < lines.length; i += 2) {
      final code = lines[i];
      final val = lines[i + 1];
      expect(code, equals(code.trim()));
      expect(int.tryParse(code), isNotNull);
      if (code == '1') {
        expect(val.trim(), isNotEmpty);
        expect(val.contains('\n') || val.contains('\r'), isFalse);
      }
      if (const {'10', '11', '20', '21', '30', '31', '40', '50', '51'}
          .contains(code)) {
        expect(val, matches(RegExp(r'^-?\d+\.\d{4}$')));
      }
    }

    // Accent normalization, empty fallback, negative zero, and ARC codes
    expect(buildDxfText('0', -0.0, 0.0, 0.0, 0.25, 'Città\nNord'),
        contains('1\r\nCitta Nord'));
    expect(buildDxfText('0', 1.0, 2.0, 0.0, 0.25, '\r\n  '),
        endsWith('1\r\n-'));
    expect(buildDxfText('0', -0.0, 0.0, 0.0, 0.25, 'A'),
        contains('10\r\n0.0000'));
    expect(
      buildDxfArc('0', 1.0, 2.0, 0.0, 3.0, 0.0, 90.0),
      '0\r\nARC\r\n8\r\n0\r\n10\r\n1.0000\r\n20\r\n2.0000\r\n30\r\n0.0000\r\n40\r\n3.0000\r\n50\r\n0.0000\r\n51\r\n90.0000',
    );
  });
}
