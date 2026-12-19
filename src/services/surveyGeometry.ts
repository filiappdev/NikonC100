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
 * Supports Gon (`300.5 G`, `399.9998G` -> `* 0.9`), DMS (`123°45'12"`, `123 45 12`),
 * and bare decimal degrees (`123.45`).
 */
export function parseHorizontalAngleDeg(raw: string | undefined | null): number | null {
  if (!raw) return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;

  // Gon / gradian angle (400 G = 360°)
  const gonMatch = trimmed.match(/^([+-]?\d+(?:[.,]\d+)?)\s*(?:gon|g)$/i);
  if (gonMatch) {
    const gon = Number(gonMatch[1].replace(',', '.'));
    return Number.isFinite(gon) ? gon * 0.9 : null;
  }

  // Match DMS pattern like 123°45'12.3" or 123°45' or 123d45m12s or 123 45 12
  const dmsMatch = trimmed.match(
    /^([+-]?\d+(?:[.,]\d+)?)\s*[°d\s]\s*(\d+(?:[.,]\d+)?)?\s*['′m\s]?\s*(\d+(?:[.,]\d+)?)?\s*["″s]?$/i,
  );
  if (
    dmsMatch &&
    (trimmed.includes('°') ||
      trimmed.includes("'") ||
      trimmed.includes(' ') ||
      /d/i.test(trimmed))
  ) {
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

function matchStationIndex(
  text: string | undefined | null,
  stations: ComputedStationPose[],
  allowBareNumber = true,
): number {
  const norm = (text ?? '').trim().toLowerCase();
  if (!norm) return -1;
  for (const cs of stations) {
    const n = cs.index + 1;
    if (
      cs.label.toLowerCase() === norm ||
      `stazione ${n}` === norm ||
      `staz ${n}` === norm ||
      `staz. ${n}` === norm ||
      `st${n}` === norm ||
      `s${n}` === norm ||
      (allowBareNumber && String(n) === norm)
    ) {
      return cs.index;
    }
  }
  return -1;
}

export function computePointRelGroundElevation(
  vdStr: string | undefined | null,
  prismHeightStr: string | undefined | null,
  fromPointStr: string | undefined | null,
  stations: SurveyStation[],
  computedStations?: ComputedStationPose[],
): number {
  const safeStations: SurveyStation[] =
    stations.length > 0 ? stations : [{ name: 'STAZIONE 1', height: '' }];

  const fromNorm = (fromPointStr ?? '').trim().toLowerCase();
  const matchedIdx = safeStations.findIndex((st, sIdx) => {
    const stLabel = st.name.trim() || `STAZIONE ${sIdx + 1}`;
    const n = sIdx + 1;
    return (
      stLabel.toLowerCase() === fromNorm ||
      `stazione ${n}` === fromNorm ||
      `staz ${n}` === fromNorm ||
      `staz. ${n}` === fromNorm ||
      `st${n}` === fromNorm ||
      `s${n}` === fromNorm ||
      String(n) === fromNorm
    );
  });
  const effectiveIdx = matchedIdx >= 0 ? matchedIdx : 0;
  const matchedStation = safeStations[effectiveIdx];
  const computedPose = computedStations?.[effectiveIdx];

  const stGround =
    computedPose && Number.isFinite(computedPose.z)
      ? computedPose.z
      : (parseMetricNumber(matchedStation?.groundElevation) ?? 0);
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

export function formatStationGroundQuotaLabel(
  st: SurveyStation | undefined | null,
  computedZ?: number,
): string {
  const g =
    computedZ !== undefined && Number.isFinite(computedZ)
      ? computedZ
      : (parseMetricNumber(st?.groundElevation) ?? 0);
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
    const manualGround = parseMetricNumber(st.groundElevation);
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
      z: manualGround ?? 0,
      hasExplicitPlanPin: Boolean(st.planParams),
    };
  });

  // Pass 1: Resolve station ground elevations relative to ST1.
  // Supports explicit groundElevation overrides, inverse backsight (ST2 -> s1/ST1:
  // Q_ST2 = Q_ST1 - (h_st2 + vd - hp)), and foresight (ST1 -> s2/ST2).
  // Never treats bare numeric detail points ('1', '2', ...) as station targets.
  const stationResolved = safeStations.map((st, idx) => {
    if (idx === 0) return true;
    return parseMetricNumber(st.groundElevation) !== null;
  });

  for (let round = 0; round < computedStations.length; round++) {
    let changed = false;

    // 1A: Prefer backsight links first (e.g. ST2 shooting s1 / ST1)
    for (const pt of points) {
      const fromIdxRaw = matchStationIndex(pt.fromPoint, computedStations, true);
      const fromIdx = fromIdxRaw >= 0 ? fromIdxRaw : pt.fromPoint.trim() ? -1 : 0;
      const toIdx = matchStationIndex(pt.toPoint, computedStations, false);
      if (fromIdx < 0 || toIdx < 0 || fromIdx === toIdx) continue;
      if (!stationResolved[fromIdx] && stationResolved[toIdx]) {
        const vd = parseMetricNumber(pt.vd) ?? 0;
        const hp = parseMetricNumber(pt.prismHeight) ?? 0;
        const dz = computedStations[fromIdx].height + vd - hp;
        computedStations[fromIdx].z = computedStations[toIdx].z - dz;
        stationResolved[fromIdx] = true;
        const hd = parseMetricNumber(pt.hd || pt.measure);
        const haDeg = parseHorizontalAngleDeg(pt.ha);
        if (hd !== null && !computedStations[fromIdx].hasExplicitPlanPin) {
          const haRad = ((haDeg ?? 0) * Math.PI) / 180;
          computedStations[fromIdx].x =
            computedStations[toIdx].x - hd * Math.sin(haRad);
          computedStations[fromIdx].y =
            computedStations[toIdx].y - hd * Math.cos(haRad);
        }
        changed = true;
      }
    }

    // 1B: Foresight links (e.g. ST1 shooting s2 / ST2)
    for (const pt of points) {
      const fromIdxRaw = matchStationIndex(pt.fromPoint, computedStations, true);
      const fromIdx = fromIdxRaw >= 0 ? fromIdxRaw : pt.fromPoint.trim() ? -1 : 0;
      const toIdx = matchStationIndex(pt.toPoint, computedStations, false);
      if (fromIdx < 0 || toIdx < 0 || fromIdx === toIdx) continue;
      if (stationResolved[fromIdx] && !stationResolved[toIdx]) {
        const vd = parseMetricNumber(pt.vd) ?? 0;
        const hp = parseMetricNumber(pt.prismHeight) ?? 0;
        const dz = computedStations[fromIdx].height + vd - hp;
        computedStations[toIdx].z = computedStations[fromIdx].z + dz;
        stationResolved[toIdx] = true;
        const hd = parseMetricNumber(pt.hd || pt.measure);
        const haDeg = parseHorizontalAngleDeg(pt.ha);
        if (hd !== null && !computedStations[toIdx].hasExplicitPlanPin) {
          const haRad = ((haDeg ?? 0) * Math.PI) / 180;
          computedStations[toIdx].x =
            computedStations[fromIdx].x + hd * Math.sin(haRad);
          computedStations[toIdx].y =
            computedStations[fromIdx].y + hd * Math.cos(haRad);
        }
        changed = true;
      }
    }

    if (!changed) break;
  }

  // Pass 2: Compute final coordinates and elevation transposed to ST1 for every point.
  const pointByName = new Map<string, ComputedPointPose>();
  const computedPoints: ComputedPointPose[] = [];

  points.forEach((pt, idx) => {
    const code = `P${String(idx + 1).padStart(2, '0')}`;
    const label = pt.toPoint.trim() || code;
    const fromKey = pt.fromPoint.trim().toLowerCase();

    const matchedStationIdx = matchStationIndex(pt.fromPoint, computedStations);
    const matchedStation =
      matchedStationIdx >= 0
        ? computedStations[matchedStationIdx]
        : !fromKey
          ? computedStations[0]
          : undefined;
    const matchedPrevPoint =
      !matchedStation && fromKey ? pointByName.get(fromKey) : undefined;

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

    const hi = matchedStation ? matchedStation.height : 0;
    const hp = parseMetricNumber(pt.prismHeight) ?? 0;
    const hd = parseMetricNumber(pt.hd || pt.measure);
    const haDeg = parseHorizontalAngleDeg(pt.ha);
    const vd = parseMetricNumber(pt.vd) ?? 0;

    // Q_rel_ST1 = Q_stazione + h_strumento + vd - hp_prisma
    const relGroundElevation = originZ + hi + vd - hp;
    const z = relGroundElevation;
    const hasMeasuredPolar = hd !== null;

    let x: number;
    let y: number;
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
  });

  return {
    stations: computedStations,
    points: computedPoints,
  };
}
