import { formatQuotaLabel, SurveyGeometryResult } from './surveyGeometry';

function sanitizeDxfText(input: string): string {
  return input
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[\r\n]+/g, ' ')
    .replace(/[^\x20-\x7E]/g, ' ')
    .trim();
}

function fmt(n: number): string {
  if (!Number.isFinite(n)) return '0.000';
  return n.toFixed(4);
}

function pair(code: number, value: string | number): string {
  return `${code}\r\n${value}`;
}

function buildDxfLine(
  layer: string,
  color: number,
  x1: number,
  y1: number,
  z1: number,
  x2: number,
  y2: number,
  z2: number,
): string {
  return [
    pair(0, 'LINE'),
    pair(8, layer),
    pair(62, color),
    pair(10, fmt(x1)),
    pair(20, fmt(y1)),
    pair(30, fmt(z1)),
    pair(11, fmt(x2)),
    pair(21, fmt(y2)),
    pair(31, fmt(z2)),
  ].join('\r\n');
}

function buildDxfCircle(
  layer: string,
  color: number,
  cx: number,
  cy: number,
  cz: number,
  radius: number,
): string {
  return [
    pair(0, 'CIRCLE'),
    pair(8, layer),
    pair(62, color),
    pair(10, fmt(cx)),
    pair(20, fmt(cy)),
    pair(30, fmt(cz)),
    pair(40, fmt(radius)),
  ].join('\r\n');
}

function buildDxfText(
  layer: string,
  color: number,
  x: number,
  y: number,
  z: number,
  height: number,
  text: string,
): string {
  return [
    pair(0, 'TEXT'),
    pair(8, layer),
    pair(62, color),
    pair(10, fmt(x)),
    pair(20, fmt(y)),
    pair(30, fmt(z)),
    pair(40, fmt(height)),
    pair(1, sanitizeDxfText(text) || '-'),
  ].join('\r\n');
}

export function buildSurveyDxfString(geometry: SurveyGeometryResult): string {
  const allCoords = [
    ...geometry.stations.map((s) => ({ x: s.x, y: s.y, z: s.z })),
    ...geometry.points.map((p) => ({ x: p.x, y: p.y, z: p.z })),
  ];

  let minX = 0;
  let maxX = 10;
  let minY = 0;
  let maxY = 10;

  if (allCoords.length > 0) {
    minX = Math.min(...allCoords.map((c) => c.x));
    maxX = Math.max(...allCoords.map((c) => c.x));
    minY = Math.min(...allCoords.map((c) => c.y));
    maxY = Math.max(...allCoords.map((c) => c.y));
  }

  const span = Math.max(4, maxX - minX, maxY - minY);
  const crossHalf = Math.min(1.8, Math.max(0.28, span * 0.022));
  const textHeight = crossHalf * 0.85;
  const quotaHeight = textHeight * 0.82;
  const pad = crossHalf * 6;

  const entities: string[] = [];

  // Survey sight lines on COLLEGAMENTI (color 8 = gray)
  geometry.points.forEach((pt) => {
    const dist2 =
      (pt.x - pt.originX) ** 2 + (pt.y - pt.originY) ** 2;
    if (dist2 > 1e-6) {
      entities.push(
        buildDxfLine(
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
  });

  // Stations: clearly visible BLUE (+) cross + circle on STAZIONI, name & quota on STAZIONI_TESTI
  geometry.stations.forEach((st) => {
    const r = crossHalf * 1.2;
    // Cross (+)
    entities.push(
      buildDxfLine('STAZIONI', 5, st.x - r, st.y, st.z, st.x + r, st.y, st.z),
      buildDxfLine('STAZIONI', 5, st.x, st.y - r, st.z, st.x, st.y + r, st.z),
      buildDxfCircle('STAZIONI', 5, st.x, st.y, st.z, r * 0.58),
    );

    const tx = st.x + r * 1.15;
    const nameY = st.y + textHeight * 0.25;
    const quotaY = st.y - quotaHeight * 1.15;
    entities.push(
      buildDxfText('STAZIONI_TESTI', 5, tx, nameY, st.z, textHeight, st.label),
      buildDxfText(
        'STAZIONI_TESTI',
        5,
        tx,
        quotaY,
        st.z,
        quotaHeight,
        formatQuotaLabel(st.z),
      ),
    );
  });

  // Survey points: clearly visible RED (X) diagonal cross + (+) hairline on PUNTI, name & quota on PUNTI_TESTI
  geometry.points.forEach((pt) => {
    const r = crossHalf;
    const d = r * 0.78;
    // Clearly visible diagonal cross (X) + upright cross (+)
    entities.push(
      buildDxfLine('PUNTI', 1, pt.x - d, pt.y - d, pt.z, pt.x + d, pt.y + d, pt.z),
      buildDxfLine('PUNTI', 1, pt.x - d, pt.y + d, pt.z, pt.x + d, pt.y - d, pt.z),
      buildDxfLine('PUNTI', 1, pt.x - r * 0.55, pt.y, pt.z, pt.x + r * 0.55, pt.y, pt.z),
      buildDxfLine('PUNTI', 1, pt.x, pt.y - r * 0.55, pt.z, pt.x, pt.y + r * 0.55, pt.z),
    );

    const tx = pt.x + r * 1.15;
    const nameY = pt.y + textHeight * 0.25;
    const quotaY = pt.y - quotaHeight * 1.15;
    entities.push(
      buildDxfText('PUNTI_TESTI', 1, tx, nameY, pt.z, textHeight, pt.label),
      buildDxfText(
        'PUNTI_TESTI',
        1,
        tx,
        quotaY,
        pt.z,
        quotaHeight,
        formatQuotaLabel(pt.z),
      ),
    );
  });

  const sections = [
    // HEADER
    [
      pair(0, 'SECTION'),
      pair(2, 'HEADER'),
      pair(9, '$ACADVER'),
      pair(1, 'AC1009'),
      pair(9, '$INSUNITS'),
      pair(70, 6),
      pair(9, '$EXTMIN'),
      pair(10, fmt(minX - pad)),
      pair(20, fmt(minY - pad)),
      pair(30, '0.0000'),
      pair(9, '$EXTMAX'),
      pair(10, fmt(maxX + pad)),
      pair(20, fmt(maxY + pad)),
      pair(30, '0.0000'),
      pair(0, 'ENDSEC'),
    ].join('\r\n'),

    // TABLES
    [
      pair(0, 'SECTION'),
      pair(2, 'TABLES'),

      // LTYPE table
      pair(0, 'TABLE'),
      pair(2, 'LTYPE'),
      pair(70, 1),
      pair(0, 'LTYPE'),
      pair(2, 'CONTINUOUS'),
      pair(70, 0),
      pair(3, 'Solid line'),
      pair(72, 65),
      pair(73, 0),
      pair(40, '0.0'),
      pair(0, 'ENDTAB'),

      // LAYER table
      pair(0, 'TABLE'),
      pair(2, 'LAYER'),
      pair(70, 6),

      ...[
        { name: '0', color: 7 },
        { name: 'STAZIONI', color: 5 },
        { name: 'STAZIONI_TESTI', color: 5 },
        { name: 'PUNTI', color: 1 },
        { name: 'PUNTI_TESTI', color: 1 },
        { name: 'COLLEGAMENTI', color: 8 },
      ].map((lay) =>
        [
          pair(0, 'LAYER'),
          pair(2, lay.name),
          pair(70, 0),
          pair(62, lay.color),
          pair(6, 'CONTINUOUS'),
        ].join('\r\n'),
      ),
      pair(0, 'ENDTAB'),

      // STYLE table
      pair(0, 'TABLE'),
      pair(2, 'STYLE'),
      pair(70, 1),
      pair(0, 'STYLE'),
      pair(2, 'STANDARD'),
      pair(70, 0),
      pair(40, '0.0'),
      pair(41, '1.0'),
      pair(50, '0.0'),
      pair(71, 0),
      pair(42, '0.2'),
      pair(3, 'txt'),
      pair(4, ''),
      pair(0, 'ENDTAB'),

      pair(0, 'ENDSEC'),
    ].join('\r\n'),

    // ENTITIES
    [
      pair(0, 'SECTION'),
      pair(2, 'ENTITIES'),
      ...entities,
      pair(0, 'ENDSEC'),
    ].join('\r\n'),

    pair(0, 'EOF'),
  ];

  return `${sections.join('\r\n')}\r\n`;
}
