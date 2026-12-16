import { SurveyPoint, SurveyStation } from '../types/survey';

export interface ComputedStationPose {
  index: number;
  label: string;
  height: number;
  x: number;
  y: number;
  z: number;
  hasExplicitPlanPin: boolean;
}

export interface ComputedPointPose {
  point: SurveyPoint;
  index: number;
  code: string;
  label: string;
  x: number;
  y: number;
  z: number;
  relGroundElevation: number;
  originX: number;
  originY: number;
  originZ: number;
  hasMeasuredPolar: boolean;
}

export interface SurveyGeometryResult {
  stations: ComputedStationPose[];
  points: ComputedPointPose[];
}

export function parseMetricNumber(raw: string | undefined | null): number | null {
  if (!raw) return null;
  const cleaned = raw
    .trim()
    .replace(/,/g, '.')
    .replace(/\s*m$/i, '')
    .trim();
  if (!cleaned) return null;
  const num = Number(cleaned);
  return Number.isFinite(num) ? num : null;
}

/**
 * Parses Horizontal Angle (HA) into decimal degrees.
 * Supports DMS (`123°45'12"`, `123° 45' 12.5"`, `123 45 12`) and decimal degrees (`123.45`).
 */
export function parseHorizontalAngleDeg(raw: string | undefined | null): number | null {
  if (!raw) return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;

  // Match DMS pattern like 123°45'12.3" or 123°45' or 123d45m12s or 123 45 12
  const dmsMatch = trimmed.match(
    /^([+-]?\d+(?:[.,]\d+)?)\s*[°d\s]\s*(\d+(?:[.,]\d+)?)?\s*['′m\s]?\s*(\d+(?:[.,]\d+)?)?\s*["″s]?$/i,
  );
  if (dmsMatch && (trimmed.includes('°') || trimmed.includes("'") || trimmed.includes(' ') || /d/i.test(trimmed))) {
    const deg = Number(dmsMatch[1].replace(',', '.'));
    const min = dmsMatch[2] ? Number(dmsMatch[2].replace(',', '.')) : 0;
    const sec = dmsMatch[3] ? Number(dmsMatch[3].replace(',', '.')) : 0;
    if (Number.isFinite(deg) && Number.isFinite(min) && Number.isFinite(sec)) {
      const sign = deg < 0 ? -1 : 1;
      return sign * (Math.abs(deg) + min / 60 + sec / 3600);
    }
  }

  const decimal = Number(trimmed.replace(',', '.').replace(/[°]/g, ''));
  return Number.isFinite(decimal) ? decimal : null;
}

export function formatQuotaLabel(z: number): string {
  if (!Number.isFinite(z)) return 'Q: 0.000 m';
  const rounded = Math.abs(z) < 0.0005 ? 0 : z;
  const sign = rounded > 0 ? '+' : '';
  return `Q: ${sign}${rounded.toFixed(3)} m`;
}

export function computePointRelGroundElevation(
  vdStr: string | undefined | null,
  prismHeightStr: string | undefined | null,
  fromPointStr: string | undefined | null,
  stations: SurveyStation[],
): number {
  const safeStations: SurveyStation[] =
    stations.length > 0 ? stations : [{ name: 'STAZIONE 1', height: '' }];

  const fromNorm = (fromPointStr ?? '').trim().toLowerCase();
  const matchedStation = safeStations.find((st, sIdx) => {
    const stLabel = st.name.trim() || `STAZIONE ${sIdx + 1}`;
    return (
      stLabel.toLowerCase() === fromNorm ||
      `stazione ${sIdx + 1}` === fromNorm ||
      `st${sIdx + 1}` === fromNorm ||
      String(sIdx + 1) === fromNorm
    );
  }) ?? safeStations[0];

  const stGround = parseMetricNumber(matchedStation?.groundElevation) ?? 0;
  const hi = parseMetricNumber(matchedStation?.height) ?? 0;
  const vd = parseMetricNumber(vdStr) ?? 0;
  const hp = parseMetricNumber(prismHeightStr) ?? 0;

  return stGround + hi + vd - hp;
}

export function formatRelGroundQuotaLabel(val: number): string {
  const rounded = Math.abs(val) < 0.0005 ? 0 : val;
  const sign = rounded > 0 ? '+' : '';
  return `q=${sign}${rounded.toFixed(2)}`;
}

export function formatStationGroundQuotaLabel(st: SurveyStation | undefined | null): string {
  const g = parseMetricNumber(st?.groundElevation) ?? 0;
  const rounded = Math.abs(g) < 0.0005 ? 0 : g;
  const sign = rounded > 0 ? '+' : '';
  return `q=${sign}${rounded.toFixed(2)}`;
}

export function computeSurveyGeometry(
  points: SurveyPoint[],
  stations: SurveyStation[],
): SurveyGeometryResult {
  const safeStations: SurveyStation[] =
    stations.length > 0 ? stations : [{ name: 'STAZIONE 1', height: '' }];

  const computedStations: ComputedStationPose[] = safeStations.map((st, idx) => {
    const label = st.name.trim() || `STAZIONE ${idx + 1}`;
    const hi = parseMetricNumber(st.height) ?? 0;
    let x = idx * 40;
    let y = 0;

    if (idx === 0) {
      x = 0;
      y = 0;
    } else if (st.planParams && safeStations[0]?.planParams) {
      x = (st.planParams.xPct - safeStations[0].planParams.xPct) * 0.5;
      y = (safeStations[0].planParams.yPct - st.planParams.yPct) * 0.5;
    }

    return {
      index: idx,
      label,
      height: hi,
      x,
      y,
      z: 0,
      hasExplicitPlanPin: Boolean(st.planParams),
    };
  });

  const findStationByFromText = (fromText: string): ComputedStationPose | undefined => {
    const norm = fromText.trim().toLowerCase();
    if (!norm) return computedStations[0];
    return computedStations.find((cs) => {
      const defaultTag = `stazione ${cs.index + 1}`;
      const shortTag = `st${cs.index + 1}`;
      return (
        cs.label.toLowerCase() === norm ||
        defaultTag === norm ||
        shortTag === norm ||
        String(cs.index + 1) === norm
      );
    });
  };

  const pointByName = new Map<string, ComputedPointPose>();
  const computedPoints: ComputedPointPose[] = [];

  points.forEach((pt, idx) => {
    const code = `P${String(idx + 1).padStart(2, '0')}`;
    const label = pt.toPoint.trim() || code;
    const fromKey = pt.fromPoint.trim().toLowerCase();

    const matchedStation = findStationByFromText(pt.fromPoint);
    const matchedPrevPoint = !matchedStation && fromKey ? pointByName.get(fromKey) : undefined;

    const originX = matchedStation
      ? matchedStation.x
      : matchedPrevPoint
        ? matchedPrevPoint.x
        : (computedStations[0]?.x ?? 0);
    const originY = matchedStation
      ? matchedStation.y
      : matchedPrevPoint
        ? matchedPrevPoint.y
        : (computedStations[0]?.y ?? 0);
    const originZ = matchedStation
      ? matchedStation.z
      : matchedPrevPoint
        ? matchedPrevPoint.z
        : (computedStations[0]?.z ?? 0);

    const originalStation = safeStations.find((st, sIdx) => {
      const stLabel = st.name.trim() || `STAZIONE ${sIdx + 1}`;
      const norm = pt.fromPoint.trim().toLowerCase();
      return stLabel.toLowerCase() === norm || `stazione ${sIdx + 1}` === norm || `st${sIdx + 1}` === norm || String(sIdx + 1) === norm;
    }) ?? safeStations[0];

    const stGround = parseMetricNumber(originalStation?.groundElevation) ?? 0;
    const hiVal = parseMetricNumber(originalStation?.height) ?? 0;
    const hi = matchedStation ? matchedStation.height : 0;
    const hp = parseMetricNumber(pt.prismHeight) ?? 0;
    const hd = parseMetricNumber(pt.hd || pt.measure);
    const haDeg = parseHorizontalAngleDeg(pt.ha);
    const vd = parseMetricNumber(pt.vd) ?? 0;
    const relGroundElevation = stGround + hiVal + vd - hp;

    let x: number;
    let y: number;
    const z = originZ + hi + vd - hp;
    const hasMeasuredPolar = hd !== null;

    if (hd !== null) {
      const haRad = ((haDeg ?? 0) * Math.PI) / 180;
      // Surveying azimuth: clockwise from North (+Y)
      x = originX + hd * Math.sin(haRad);
      y = originY + hd * Math.cos(haRad);
    } else if (pt.planParams) {
      const refPin = safeStations[0]?.planParams;
      if (refPin) {
        x = (pt.planParams.xPct - refPin.xPct) * 0.5;
        y = (refPin.yPct - pt.planParams.yPct) * 0.5;
      } else {
        x = pt.planParams.xPct * 0.5;
        y = (100 - pt.planParams.yPct) * 0.5;
      }
    } else {
      x = originX + (idx + 1) * 2;
      y = originY - 2;
    }

    const pose: ComputedPointPose = {
      point: pt,
      index: idx,
      code,
      label,
      x,
      y,
      z,
      relGroundElevation,
      originX,
      originY,
      originZ,
      hasMeasuredPolar,
    };

    computedPoints.push(pose);
    if (pt.toPoint.trim()) {
      pointByName.set(pt.toPoint.trim().toLowerCase(), pose);
    }
    pointByName.set(code.toLowerCase(), pose);

    // If a later station matches this target point name, chain its position & elevation
    const targetLower = label.toLowerCase();
    computedStations.forEach((st) => {
      if (st.index > 0 && st.label.toLowerCase() === targetLower) {
        st.x = x;
        st.y = y;
        st.z = z;
      }
    });
  });

  return {
    stations: computedStations,
    points: computedPoints,
  };
}
