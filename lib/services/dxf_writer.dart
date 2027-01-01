import 'dart:math' as math;
import 'survey_geometry.dart';

String _sanitizeDxfText(String input) {
  const accentMap = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ä': 'a',
    'À': 'A',
    'Á': 'A',
    'Â': 'A',
    'Ä': 'A',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'È': 'E',
    'É': 'E',
    'Ê': 'E',
    'Ë': 'E',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'Ì': 'I',
    'Í': 'I',
    'Î': 'I',
    'Ï': 'I',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'ö': 'o',
    'Ò': 'O',
    'Ó': 'O',
    'Ô': 'O',
    'Ö': 'O',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'Ù': 'U',
    'Ú': 'U',
    'Û': 'U',
    'Ü': 'U',
  };
  final sb = StringBuffer();
  for (final ch in input.split('')) {
    sb.write(accentMap[ch] ?? ch);
  }
  final clean = sb
      .toString()
      .replaceAll('\r', ' ')
      .replaceAll('\n', ' ')
      .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return clean.isEmpty ? '-' : clean;
}

String _fmt(double n) {
  if (!n.isFinite) return '0.0000';
  final formatted = n.toStringAsFixed(4).replaceAll(',', '.');
  return formatted == '-0.0000' ? '0.0000' : formatted;
}

String _pair(int code, Object value) => '$code\r\n$value';

String buildDxfLine(
  String layer,
  double x1,
  double y1,
  double z1,
  double x2,
  double y2,
  double z2,
) {
  final safeLayer = _sanitizeDxfText(layer);
  return [
    _pair(0, 'LINE'),
    _pair(8, safeLayer),
    _pair(10, _fmt(x1)),
    _pair(20, _fmt(y1)),
    _pair(30, _fmt(z1)),
    _pair(11, _fmt(x2)),
    _pair(21, _fmt(y2)),
    _pair(31, _fmt(z2)),
  ].join('\r\n');
}

String buildDxfCircle(
  String layer,
  double cx,
  double cy,
  double cz,
  double radius,
) {
  final safeLayer = _sanitizeDxfText(layer);
  final safeRadius = radius.isFinite && radius > 0.0 ? radius : 0.01;
  return [
    _pair(0, 'CIRCLE'),
    _pair(8, safeLayer),
    _pair(10, _fmt(cx)),
    _pair(20, _fmt(cy)),
    _pair(30, _fmt(cz)),
    _pair(40, _fmt(safeRadius)),
  ].join('\r\n');
}

String buildDxfArc(
  String layer,
  double cx,
  double cy,
  double cz,
  double radius,
  double startAngleDeg,
  double endAngleDeg,
) {
  final safeLayer = _sanitizeDxfText(layer);
  final safeRadius = radius.isFinite && radius > 0.0 ? radius : 0.01;
  return [
    _pair(0, 'ARC'),
    _pair(8, safeLayer),
    _pair(10, _fmt(cx)),
    _pair(20, _fmt(cy)),
    _pair(30, _fmt(cz)),
    _pair(40, _fmt(safeRadius)),
    _pair(50, _fmt(startAngleDeg)),
    _pair(51, _fmt(endAngleDeg)),
  ].join('\r\n');
}

String buildDxfText(
  String layer,
  double x,
  double y,
  double z,
  double height,
  String text,
) {
  final safeLayer = _sanitizeDxfText(layer);
  final safeHeight = height.isFinite && height > 0.0 ? height : 0.1;
  final clean = _sanitizeDxfText(text);
  return [
    _pair(0, 'TEXT'),
    _pair(8, safeLayer),
    _pair(10, _fmt(x)),
    _pair(20, _fmt(y)),
    _pair(30, _fmt(z)),
    _pair(40, _fmt(safeHeight)),
    _pair(1, clean),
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

  final entities = <String>[];

  for (final pt in geometry.points) {
    final dx = pt.x - pt.originX;
    final dy = pt.y - pt.originY;
    if (dx * dx + dy * dy > 1e-6) {
      entities.add(
        buildDxfLine(
          'COLLEGAMENTI',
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
      buildDxfLine('STAZIONI', st.x - r, st.y, st.z, st.x + r, st.y, st.z),
      buildDxfLine('STAZIONI', st.x, st.y - r, st.z, st.x, st.y + r, st.z),
      buildDxfCircle('STAZIONI', st.x, st.y, st.z, r * 0.58),
    ]);

    final tx = st.x + r * 1.15;
    final nameY = st.y + textHeight * 0.25;
    final quotaY = st.y - quotaHeight * 1.15;
    entities.addAll([
      buildDxfText('STAZIONI_TESTI', tx, nameY, st.z, textHeight, st.label),
      buildDxfText(
        'STAZIONI_TESTI',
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
      buildDxfLine('PUNTI', pt.x - d, pt.y - d, pt.z, pt.x + d, pt.y + d, pt.z),
      buildDxfLine('PUNTI', pt.x - d, pt.y + d, pt.z, pt.x + d, pt.y - d, pt.z),
      buildDxfLine('PUNTI', pt.x - r * 0.55, pt.y, pt.z, pt.x + r * 0.55, pt.y, pt.z),
      buildDxfLine('PUNTI', pt.x, pt.y - r * 0.55, pt.z, pt.x, pt.y + r * 0.55, pt.z),
    ]);

    final tx = pt.x + r * 1.15;
    final nameY = pt.y + textHeight * 0.25;
    final quotaY = pt.y - quotaHeight * 1.15;
    entities.addAll([
      buildDxfText('PUNTI_TESTI', tx, nameY, pt.z, textHeight, pt.label),
      buildDxfText(
        'PUNTI_TESTI',
        tx,
        quotaY,
        pt.z,
        quotaHeight,
        formatQuotaLabel(pt.z),
      ),
    ]);
  }

  const layers = <(String name, int color)>[
    ('0', 7),
    ('STAZIONI', 5),
    ('STAZIONI_TESTI', 5),
    ('PUNTI', 1),
    ('PUNTI_TESTI', 1),
    ('COLLEGAMENTI', 8),
  ];

  final out = <String>[
    // 1. HEADER (R12 AC1009 minimale rigoroso)
    _pair(0, 'SECTION'),
    _pair(2, 'HEADER'),
    _pair(9, r'$ACADVER'),
    _pair(1, 'AC1009'),
    _pair(0, 'ENDSEC'),
    // 2. TABLES (tabella LAYER R12 esplicita)
    _pair(0, 'SECTION'),
    _pair(2, 'TABLES'),
    _pair(0, 'TABLE'),
    _pair(2, 'LAYER'),
    _pair(70, layers.length),
    for (final lay in layers) ...[
      _pair(0, 'LAYER'),
      _pair(2, lay.$1),
      _pair(70, 0),
      _pair(62, lay.$2),
      _pair(6, 'CONTINUOUS'),
    ],
    _pair(0, 'ENDTAB'),
    _pair(0, 'ENDSEC'),
    // 3. ENTITIES
    _pair(0, 'SECTION'),
    _pair(2, 'ENTITIES'),
    ...entities,
    _pair(0, 'ENDSEC'),
    _pair(0, 'EOF'),
  ];

  return '${out.join('\r\n')}\r\n';
}
