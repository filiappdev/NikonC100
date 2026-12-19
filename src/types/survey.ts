export type DistoModel = 'CLASSIC' | 'D5';

export type PhotoSource = 'CAMERA' | 'GALLERY';

export type PlanIndex = number;

export const DEFAULT_PLAN_COUNT = 2;
export const MAX_PLAN_COUNT = 20;

export function normalizePlanIndex(raw: unknown, max: number = MAX_PLAN_COUNT): PlanIndex {
  const n = typeof raw === 'number' ? Math.trunc(raw) : Number(raw);
  if (Number.isFinite(n) && n >= 1 && n <= max) return n;
  return 1;
}

export function getProjectPlans(project: {
  plan1ImgPath?: string | null;
  plan2ImgPath?: string | null;
  planImgPaths?: (string | null)[];
}): (string | null)[] {
  if (Array.isArray(project.planImgPaths) && project.planImgPaths.length >= DEFAULT_PLAN_COUNT) {
    return project.planImgPaths.map((p) => (typeof p === 'string' && p ? p : null));
  }
  return [project.plan1ImgPath ?? null, project.plan2ImgPath ?? null];
}

export function getPlanImageAt(
  plans: (string | null)[],
  planIndex: PlanIndex,
): string | null {
  if (planIndex < 1 || planIndex > plans.length) return null;
  return plans[planIndex - 1] ?? null;
}

export type ProjectStatus = 'ACTIVE' | 'CLOSED';

export function getDistoLabel(model: DistoModel): string {
  return model === 'D5' ? 'DISTO D5' : 'DISTO Classic';
}

export interface CrosshairParams {
  xPct: number;
  yPct: number;
  scale: number;
  angleDeg: number;
}

export const DEFAULT_CROSSHAIR_PARAMS: CrosshairParams = {
  xPct: 50,
  yPct: 50,
  scale: 1.2,
  angleDeg: 0,
};

export const DEFAULT_PLAN_CROSSHAIR_PARAMS: CrosshairParams = {
  xPct: 50,
  yPct: 50,
  scale: 0.75,
  angleDeg: 0,
};

export interface SurveyStation {
  name: string;
  height: string;
  groundElevation?: string;
  planIndex?: PlanIndex;
  planParams?: CrosshairParams | null;
}

export interface SurveyProject {
  id: string;
  projectTitle: string;
  surveyDateTime: string;
  startCoordinates: string;
  stations: SurveyStation[];
  distoModel: DistoModel;
  plan1ImgPath: string | null;
  plan2ImgPath: string | null;
  planImgPaths?: (string | null)[];
  status: ProjectStatus;
  createdAtMillis: number;
  updatedAtMillis: number;
}

export interface SurveyPoint {
  id: number;
  projectId: string;
  timestampMillis: number;
  distoModel: DistoModel;
  measure: string;
  ha: string;
  hd: string;
  vd: string;
  screenImgPath: string | null;
  fromPoint: string;
  toPoint: string;
  prismHeight: string;
  notes: string;
  planIndex: PlanIndex;
  planParams: CrosshairParams | null;
  refDaNotes: string;
  refDaImgPath: string | null;
  refDaRawPath: string | null;
  refDaParams: CrosshairParams;
  refAImgPath: string | null;
  refARawPath: string | null;
  refAParams: CrosshairParams;
}

export interface SurveySettings {
  isDarkTheme: boolean;
  activeProjectId?: string;
  projectTitle: string;
  surveyDateTime: string;
  startCoordinates: string;
  stations?: SurveyStation[];
  distoModel: DistoModel;
}

export function formatLocalDateTimeInput(date: Date = new Date()): string {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

export type VoiceField = 'FROM_POINT' | 'TO_POINT' | 'NOTES';

export interface CrosshairEditTarget {
  isDa: boolean;
  rawPath: string;
  initialParams: CrosshairParams;
  existingPointId?: number;
}

export interface PlanExistingMarker {
  code: string;
  label: string;
  subLabel?: string;
  params: CrosshairParams;
  color?: 'red' | 'blue';
  kind?: 'station' | 'point';
}

export interface PlanEditTarget {
  planIndex: PlanIndex;
  planImgPath: string;
  labelText: string;
  subLabel?: string;
  initialParams: CrosshairParams | null;
  existingMarkers: PlanExistingMarker[];
  existingPointId?: number;
  stationIndex?: number;
  markerColor?: 'red' | 'blue';
  kind?: 'station' | 'point';
  availablePlans?: (string | null)[];
}

export interface SurveyDraftState {
  measure: string;
  ha: string;
  hd: string;
  vd: string;
  screenImgPath: string | null;
  fromPoint: string;
  toPoint: string;
  prismHeight: string;
  notes: string;
  planIndex: PlanIndex;
  planParams: CrosshairParams | null;
  refDaNotes: string;
  refDaImgPath: string | null;
  refDaRawPath: string | null;
  refDaParams: CrosshairParams;
  refAImgPath: string | null;
  refARawPath: string | null;
  refAParams: CrosshairParams;
}

export const INITIAL_DRAFT_STATE: SurveyDraftState = {
  measure: '',
  ha: '',
  hd: '',
  vd: '',
  screenImgPath: null,
  fromPoint: '',
  toPoint: '',
  prismHeight: '',
  notes: '',
  planIndex: 1,
  planParams: null,
  refDaNotes: '',
  refDaImgPath: null,
  refDaRawPath: null,
  refDaParams: { ...DEFAULT_CROSSHAIR_PARAMS },
  refAImgPath: null,
  refARawPath: null,
  refAParams: { ...DEFAULT_CROSSHAIR_PARAMS },
};

export type CameraCaptureMode =
  | 'SCREEN_OCR'
  | 'REF_DA_CROSSHAIR'
  | 'REF_A_CROSSHAIR'
  | `PLAN_${number}`;

export type ExportFormat = 'XLSX' | 'CSV' | 'DXF' | 'ZIP';
