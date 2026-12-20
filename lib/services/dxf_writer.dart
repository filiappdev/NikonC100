import 'dart:math' as math;
import 'survey_geometry.dart';

String _sanitizeDxfText(String input) {
  return input
      .replaceAll('\r', ' ')
      .replaceAll('\n', ' ')
      .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ')
      .trim();
}

String _fmt(double n) {
  if (!n.isFinite) return '0.0000';
  return n.toStringAsFixed(4);
}

String _pair(int code, Object value) => '$code\r\n$value';

String _buildDxfLine(
  String layer,
  int color,
  double x1,
  double y1,
  double z1,
  double x2,
  double y2,
  double z2,
) {
  return [
    _pair(0, 'LINE'),
    _pair(8, layer),
    _pair(62, color),
    _pair(10, _fmt(x1)),
    _pair(20, _fmt(y1)),
    _pair(30, _fmt(z1)),
    _pair(11, _fmt(x2)),
    _pair(21, _fmt(y2)),
    _pair(31, _fmt(z2)),
  ].join('\r\n');
}

String _buildDxfCircle(
  String layer,
  int color,
  double cx,
  double cy,
  double cz,
  double radius,
) {
  return [
    _pair(0, 'CIRCLE'),
    _pair(8, layer),
    _pair(62, color),
    _pair(10, _fmt(cx)),
    _pair(20, _fmt(cy)),
    _pair(30, _fmt(cz)),
    _pair(40, _fmt(radius)),
  ].join('\r\n');
}

String _buildDxfText(
  String layer,
  int color,
  double x,
  double y,
  double z,
  double height,
  String text,
) {
  final clean = _sanitizeDxfText(text);
  return [
    _pair(0, 'TEXT'),
    _pair(8, layer),
    _pair(62, color),
    _pair(10, _fmt(x)),
    _pair(20, _fmt(y)),
    _pair(30, _fmt(z)),
    _pair(40, _fmt(height)),
    _pair(1, clean.isEmpty ? '-' : clean),
  ].join('\r\n');
}

String buildSurveyDxfString(SurveyGeometryResult geometry) {
  final allCoords = <(double x, double y, double z)>[
    for (final s in geometry.stations) (s.x, s.y, s.z),
    for (final p in geometry.points) (p.x, p.y, p.z),
  ];

  var minX = 0.0;
  var maxX = 10.0;
  var minY = 0.0;
  var maxY = 10.0;

  if (allCoords.isNotEmpty) {
    minX = allCoords.map((c) => c.$1).reduce(math.min);
    maxX = allCoords.map((c) => c.$1).reduce(math.max);
    minY = allCoords.map((c) => c.$2).reduce(math.min);
    maxY = allCoords.map((c) => c.$2).reduce(math.max);
  }

  final span = math.max(4.0, math.max(maxX - minX, maxY - minY));
  final crossHalf = (span * 0.022).clamp(0.28, 1.8).toDouble();
  final textHeight = crossHalf * 0.85;
  final quotaHeight = textHeight * 0.82;
  final pad = crossHalf * 6.0;

  final entities = <String>[];

  for (final pt in geometry.points) {
    final dx = pt.x - pt.originX;
    final dy = pt.y - pt.originY;
    if (dx * dx + dy * dy > 1e-6) {
      entities.add(
        _buildDxfLine(
          'COLLEGAMENTI',
          8,
          pt.originX,
          pt.originY,
          pt.originZ,
          pt.x,
          pt.y,
          pt.z,
        ),
      );
    }
  }

  for (final st in geometry.stations) {
    final r = crossHalf * 1.2;
    entities.addAll([
      _buildDxfLine('STAZIONI', 5, st.x - r, st.y, st.z, st.x + r, st.y, st.z),
      _buildDxfLine('STAZIONI', 5, st.x, st.y - r, st.z, st.x, st.y + r, st.z),
      _buildDxfCircle('STAZIONI', 5, st.x, st.y, st.z, r * 0.58),
    ]);

    final tx = st.x + r * 1.15;
    final nameY = st.y + textHeight * 0.25;
    final quotaY = st.y - quotaHeight * 1.15;
    entities.addAll([
      _buildDxfText('STAZIONI_TESTI', 5, tx, nameY, st.z, textHeight, st.label),
      _buildDxfText(
        'STAZIONI_TESTI',
        5,
        tx,
        quotaY,
        st.z,
        quotaHeight,
        formatQuotaLabel(st.z),
      ),
    ]);
  }

  for (final pt in geometry.points) {
    final r = crossHalf;
    final d = r * 0.78;
    entities.addAll([
      _buildDxfLine('PUNTI', 1, pt.x - d, pt.y - d, pt.z, pt.x + d, pt.y + d, pt.z),
      _buildDxfLine('PUNTI', 1, pt.x - d, pt.y + d, pt.z, pt.x + d, pt.y - d, pt.z),
      _buildDxfLine(
        'PUNTI',
        1,
        pt.x - r * 0.55,
        pt.y,
        pt.z,
        pt.x + r * 0.55,
        pt.y,
        pt.z,
      ),
      _buildDxfLine(
        'PUNTI',
        1,
        pt.x,
        pt.y - r * 0.55,
        pt.z,
        pt.x,
        pt.y + r * 0.55,
        pt.z,
      ),
    ]);

    final tx = pt.x + r * 1.15;
    final nameY = pt.y + textHeight * 0.25;
    final quotaY = pt.y - quotaHeight * 1.15;
    entities.addAll([
      _buildDxfText('PUNTI_TESTI', 1, tx, nameY, pt.z, textHeight, pt.label),
      _buildDxfText(
        'PUNTI_TESTI',
        1,
        tx,
        quotaY,
        pt.z,
        quotaHeight,
        formatQuotaLabel(pt.z),
      ),
    ]);
  }

  final layers = <(String name, int color)>[
    ('0', 7),
    ('STAZIONI', 5),
    ('STAZIONI_TESTI', 5),
    ('PUNTI', 1),
    ('PUNTI_TESTI', 1),
    ('COLLEGAMENTI', 8),
  ];

  final sections = [
    [
      _pair(0, 'SECTION'),
      _pair(2, 'HEADER'),
      _pair(9, r'$ACADVER'),
      _pair(1, 'AC1009'),
      _pair(9, r'$INSUNITS'),
      _pair(70, 6),
      _pair(9, r'$EXTMIN'),
      _pair(10, _fmt(minX - pad)),
      _pair(20, _fmt(minY - pad)),
      _pair(30, '0.0000'),
      _pair(9, r'$EXTMAX'),
      _pair(10, _fmt(maxX + pad)),
      _pair(20, _fmt(maxY + pad)),
      _pair(30, '0.0000'),
      _pair(0, 'ENDSEC'),
    ].join('\r\n'),
    [
      _pair(0, 'SECTION'),
      _pair(2, 'TABLES'),
      _pair(0, 'TABLE'),
      _pair(2, 'LTYPE'),
      _pair(70, 1),
      _pair(0, 'LTYPE'),
      _pair(2, 'CONTINUOUS'),
      _pair(70, 0),
      _pair(3, 'Solid line'),
      _pair(72, 65),
      _pair(73, 0),
      _pair(40, '0.0'),
      _pair(0, 'ENDTAB'),
      _pair(0, 'TABLE'),
      _pair(2, 'LAYER'),
      _pair(70, 6),
      for (final lay in layers)
        [
          _pair(0, 'LAYER'),
          _pair(2, lay.$1),
          _pair(70, 0),
          _pair(62, lay.$2),
          _pair(6, 'CONTINUOUS'),
        ].join('\r\n'),
      _pair(0, 'ENDTAB'),
      _pair(0, 'TABLE'),
      _pair(2, 'STYLE'),
      _pair(70, 1),
      _pair(0, 'STYLE'),
      _pair(2, 'STANDARD'),
      _pair(70, 0),
      _pair(40, '0.0'),
      _pair(41, '1.0'),
      _pair(50, '0.0'),
      _pair(71, 0),
      _pair(42, '0.2'),
      _pair(3, 'txt'),
      _pair(4, ''),
      _pair(0, 'ENDTAB'),
      _pair(0, 'ENDSEC'),
    ].join('\r\n'),
    [
      _pair(0, 'SECTION'),
      _pair(2, 'ENTITIES'),
      ...entities,
      _pair(0, 'ENDSEC'),
    ].join('\r\n'),
    _pair(0, 'EOF'),
  ];

  return '${sections.join('\r\n')}\r\n';
}
