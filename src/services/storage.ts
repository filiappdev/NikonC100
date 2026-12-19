import {
  DEFAULT_CROSSHAIR_PARAMS,
  formatLocalDateTimeInput,
  getProjectPlans,
  normalizePlanIndex,
  PhotoSource,
  PlanIndex,
  SurveyPoint,
  SurveyProject,
  SurveySettings,
  SurveyStation,
} from '../types/survey';

const DB_NAME = 'rilievo_disto_db';
const DB_VERSION = 2;
const STORE_POINTS = 'survey_points';
const STORE_PROJECTS = 'survey_projects';
const SETTINGS_KEY = 'rilievo_disto_settings';
const PHOTO_SOURCE_KEY = 'rilievo_disto_photo_source';
const ACTIVE_PROJECT_KEY = 'rilievo_disto_active_project_id';

let memoryPointsFallback: SurveyPoint[] = [];
let memoryProjectsFallback: SurveyProject[] = [];

export function createProjectId(): string {
  const rand = Math.random().toString(36).slice(2, 8);
  return `proj_${Date.now()}_${rand}`;
}

interface LegacyStationHolder {
  stations?: unknown;
  instrumentHeight?: unknown;
  station1?: unknown;
  station1Height?: unknown;
  station2?: unknown;
  station2Height?: unknown;
  station3?: unknown;
  station3Height?: unknown;
}

export function normalizeStations(raw: LegacyStationHolder): SurveyStation[] {
  if (Array.isArray(raw.stations) && raw.stations.length > 0) {
    const clean = raw.stations
      .slice(0, 20)
      .map((item): SurveyStation => {
        const obj =
          typeof item === 'object' && item !== null
            ? (item as {
                name?: unknown;
                height?: unknown;
                planIndex?: unknown;
                planParams?: unknown;
              })
            : {};
        const p =
          typeof obj.planParams === 'object' && obj.planParams !== null
            ? (obj.planParams as {
                xPct?: unknown;
                yPct?: unknown;
                scale?: unknown;
                angleDeg?: unknown;
              })
            : null;
        const validParams =
          p &&
          typeof p.xPct === 'number' &&
          typeof p.yPct === 'number' &&
          typeof p.scale === 'number' &&
          typeof p.angleDeg === 'number'
            ? {
                xPct: p.xPct,
                yPct: p.yPct,
                scale: p.scale,
                angleDeg: p.angleDeg,
              }
            : null;
        return {
          name: typeof obj.name === 'string' ? obj.name : '',
          height: typeof obj.height === 'string' ? obj.height : '',
          groundElevation: typeof (obj as { groundElevation?: unknown }).groundElevation === 'string' ? (obj as { groundElevation?: unknown }).groundElevation as string : '',
          planIndex: normalizePlanIndex(obj.planIndex),
          planParams: validParams,
        };
      });
    if (clean.length > 0) return clean;
  }

  const s1Name = typeof raw.station1 === 'string' ? raw.station1 : '';
  const s1H =
    typeof raw.station1Height === 'string'
      ? raw.station1Height
      : typeof raw.instrumentHeight === 'string'
        ? raw.instrumentHeight
        : '';
  const list: SurveyStation[] = [{ name: s1Name, height: s1H }];

  const s2Name = typeof raw.station2 === 'string' ? raw.station2 : '';
  const s2H = typeof raw.station2Height === 'string' ? raw.station2Height : '';
  if (s2Name.trim() || s2H.trim()) {
    list.push({ name: s2Name, height: s2H });
  }

  const s3Name = typeof raw.station3 === 'string' ? raw.station3 : '';
  const s3H = typeof raw.station3Height === 'string' ? raw.station3Height : '';
  if (s3Name.trim() || s3H.trim()) {
    list.push({ name: s3Name, height: s3H });
  }

  return list;
}

export function createNewProjectObject(
  overrides: Partial<SurveyProject> & LegacyStationHolder = {},
): SurveyProject {
  const now = Date.now();
  const planImgPaths = getProjectPlans(overrides);
  return {
    id: overrides.id ?? createProjectId(),
    projectTitle: overrides.projectTitle ?? '',
    surveyDateTime: overrides.surveyDateTime ?? formatLocalDateTimeInput(),
    startCoordinates: overrides.startCoordinates ?? '',
    stations: normalizeStations(overrides),
    distoModel: overrides.distoModel ?? 'CLASSIC',
    plan1ImgPath: planImgPaths[0] ?? null,
    plan2ImgPath: planImgPaths[1] ?? null,
    planImgPaths,
    status: overrides.status ?? 'ACTIVE',
    createdAtMillis: overrides.createdAtMillis ?? now,
    updatedAtMillis: overrides.updatedAtMillis ?? now,
  };
}

function openDb(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    if (typeof indexedDB === 'undefined') {
      reject(new Error('IndexedDB not supported'));
      return;
    }
    const req = indexedDB.open(DB_NAME, DB_VERSION);
    req.onupgradeneeded = () => {
      const db = req.result;
      const tx = req.transaction;
      let pointsStore: IDBObjectStore;
      if (!db.objectStoreNames.contains(STORE_POINTS)) {
        pointsStore = db.createObjectStore(STORE_POINTS, {
          keyPath: 'id',
          autoIncrement: true,
        });
      } else {
        pointsStore = tx!.objectStore(STORE_POINTS);
      }
      if (!pointsStore.indexNames.contains('by_project')) {
        pointsStore.createIndex('by_project', 'projectId', { unique: false });
      }
      if (!db.objectStoreNames.contains(STORE_PROJECTS)) {
        db.createObjectStore(STORE_PROJECTS, { keyPath: 'id' });
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error ?? new Error('IndexedDB open error'));
  });
}

function normalizePoint(raw: Partial<SurveyPoint>, fallbackProjectId: string): SurveyPoint {
  const planIndex: PlanIndex = normalizePlanIndex(raw.planIndex);
  return {
    id: Number(raw.id ?? 0),
    projectId:
      typeof raw.projectId === 'string' && raw.projectId.trim().length > 0
        ? raw.projectId
        : fallbackProjectId,
    timestampMillis: Number(raw.timestampMillis ?? Date.now()),
    distoModel: raw.distoModel === 'D5' ? 'D5' : 'CLASSIC',
    measure: typeof raw.measure === 'string' ? raw.measure : '',
    ha: typeof raw.ha === 'string' ? raw.ha : '',
    hd:
      typeof raw.hd === 'string'
        ? raw.hd
        : typeof raw.measure === 'string'
          ? raw.measure
          : '',
    vd: typeof raw.vd === 'string' ? raw.vd : '',
    screenImgPath: raw.screenImgPath ?? null,
    fromPoint: typeof raw.fromPoint === 'string' ? raw.fromPoint : '',
    toPoint: typeof raw.toPoint === 'string' ? raw.toPoint : '',
    prismHeight: typeof raw.prismHeight === 'string' ? raw.prismHeight : '',
    notes: typeof raw.notes === 'string' ? raw.notes : '',
    planIndex,
    planParams: raw.planParams ?? null,
    refDaNotes: typeof raw.refDaNotes === 'string' ? raw.refDaNotes : '',
    refDaImgPath: raw.refDaImgPath ?? null,
    refDaRawPath: raw.refDaRawPath ?? null,
    refDaParams: raw.refDaParams ?? { ...DEFAULT_CROSSHAIR_PARAMS },
    refAImgPath: raw.refAImgPath ?? null,
    refARawPath: raw.refARawPath ?? null,
    refAParams: raw.refAParams ?? { ...DEFAULT_CROSSHAIR_PARAMS },
  };
}

function sortPoints(list: SurveyPoint[]): SurveyPoint[] {
  return list.slice().sort((a, b) => {
    if (a.timestampMillis !== b.timestampMillis) {
      return a.timestampMillis - b.timestampMillis;
    }
    return a.id - b.id;
  });
}

function sortProjects(list: SurveyProject[]): SurveyProject[] {
  return list.slice().sort((a, b) => b.updatedAtMillis - a.updatedAtMillis);
}

export async function getAllProjects(): Promise<SurveyProject[]> {
  try {
    const db = await openDb();
    return await new Promise<SurveyProject[]>((resolve, reject) => {
      const tx = db.transaction(STORE_PROJECTS, 'readonly');
      const store = tx.objectStore(STORE_PROJECTS);
      const req = store.getAll();
      req.onsuccess = () => {
        const list = (req.result as Partial<SurveyProject>[]).map((p) =>
          createNewProjectObject(p),
        );
        resolve(sortProjects(list));
      };
      req.onerror = () => reject(req.error);
    });
  } catch {
    return sortProjects(memoryProjectsFallback);
  }
}

export async function saveProject(project: SurveyProject): Promise<void> {
  try {
    const db = await openDb();
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE_PROJECTS, 'readwrite');
      const store = tx.objectStore(STORE_PROJECTS);
      const req = store.put(project);
      req.onsuccess = () => resolve();
      req.onerror = () => reject(req.error);
    });
  } catch {
    const idx = memoryProjectsFallback.findIndex((p) => p.id === project.id);
    if (idx >= 0) {
      memoryProjectsFallback = memoryProjectsFallback.map((p) =>
        p.id === project.id ? project : p,
      );
    } else {
      memoryProjectsFallback = [project, ...memoryProjectsFallback];
    }
  }
}

export async function deleteProject(projectId: string): Promise<void> {
  try {
    const db = await openDb();
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction([STORE_PROJECTS, STORE_POINTS], 'readwrite');
      tx.objectStore(STORE_PROJECTS).delete(projectId);
      const ptsStore = tx.objectStore(STORE_POINTS);
      const getAllReq = ptsStore.getAll();
      getAllReq.onsuccess = () => {
        const all = getAllReq.result as Partial<SurveyPoint>[];
        all.forEach((pt) => {
          if (pt.projectId === projectId && typeof pt.id === 'number') {
            ptsStore.delete(pt.id);
          }
        });
      };
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error);
    });
  } catch {
    memoryProjectsFallback = memoryProjectsFallback.filter((p) => p.id !== projectId);
    memoryPointsFallback = memoryPointsFallback.filter((pt) => pt.projectId !== projectId);
  }
}

export async function getAllSurveyPoints(projectId?: string): Promise<SurveyPoint[]> {
  try {
    const db = await openDb();
    return await new Promise<SurveyPoint[]>((resolve, reject) => {
      const tx = db.transaction(STORE_POINTS, 'readonly');
      const store = tx.objectStore(STORE_POINTS);
      const req = store.getAll();
      req.onsuccess = () => {
        const rawList = req.result as Partial<SurveyPoint>[];
        const fallbackProj = loadActiveProjectId() || 'proj_default';
        const normalized = rawList.map((r) => normalizePoint(r, fallbackProj));
        const filtered = projectId
          ? normalized.filter((pt) => pt.projectId === projectId)
          : normalized;
        resolve(sortPoints(filtered));
      };
      req.onerror = () => reject(req.error);
    });
  } catch {
    const filtered = projectId
      ? memoryPointsFallback.filter((pt) => pt.projectId === projectId)
      : memoryPointsFallback;
    return sortPoints(filtered);
  }
}

export async function bootstrapWorkspaceStorage(): Promise<{
  projects: SurveyProject[];
  activeProject: SurveyProject;
  allPoints: SurveyPoint[];
}> {
  const settings = loadSurveySettings();
  let projects = await getAllProjects();
  let allPoints = await getAllSurveyPoints();

  if (projects.length === 0) {
    const initialId =
      settings.activeProjectId && settings.activeProjectId.trim().length > 0
        ? settings.activeProjectId
        : 'proj_initial';
    const initialProject = createNewProjectObject({
      id: initialId,
      projectTitle: settings.projectTitle,
      surveyDateTime: settings.surveyDateTime,
      startCoordinates: settings.startCoordinates,
      stations: settings.stations ?? [{ name: '', height: '' }],
      distoModel: settings.distoModel,
      status: 'ACTIVE',
    });
    await saveProject(initialProject);
    projects = [initialProject];

    // Migrate any legacy v1 points without projectId
    const migrated: SurveyPoint[] = [];
    for (const pt of allPoints) {
      if (!pt.projectId || pt.projectId === 'proj_default') {
        const fixed = { ...pt, projectId: initialProject.id };
        await updateSurveyPoint(fixed);
        migrated.push(fixed);
      } else {
        migrated.push(pt);
      }
    }
    allPoints = migrated;
    saveActiveProjectId(initialProject.id);
  }

  const savedActiveId = loadActiveProjectId() || settings.activeProjectId;
  const activeProject =
    projects.find((p) => p.id === savedActiveId) ?? projects[0];
  saveActiveProjectId(activeProject.id);

  return {
    projects: sortProjects(projects),
    activeProject,
    allPoints: sortPoints(allPoints),
  };
}

export async function insertSurveyPoint(
  point: Omit<SurveyPoint, 'id'>,
): Promise<SurveyPoint> {
  try {
    const db = await openDb();
    const id = await new Promise<number>((resolve, reject) => {
      const tx = db.transaction(STORE_POINTS, 'readwrite');
      const store = tx.objectStore(STORE_POINTS);
      const req = store.add(point);
      req.onsuccess = () => resolve(Number(req.result));
      req.onerror = () => reject(req.error);
    });
    return { ...point, id };
  } catch {
    const nextId = (memoryPointsFallback.at(-1)?.id ?? 0) + 1;
    const created: SurveyPoint = { ...point, id: nextId };
    memoryPointsFallback.push(created);
    return created;
  }
}

export async function updateSurveyPoint(point: SurveyPoint): Promise<void> {
  try {
    const db = await openDb();
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE_POINTS, 'readwrite');
      const store = tx.objectStore(STORE_POINTS);
      const req = store.put(point);
      req.onsuccess = () => resolve();
      req.onerror = () => reject(req.error);
    });
  } catch {
    memoryPointsFallback = memoryPointsFallback.map((p) =>
      p.id === point.id ? point : p,
    );
  }
}

export async function deleteSurveyPoint(id: number): Promise<void> {
  try {
    const db = await openDb();
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE_POINTS, 'readwrite');
      const store = tx.objectStore(STORE_POINTS);
      const req = store.delete(id);
      req.onsuccess = () => resolve();
      req.onerror = () => reject(req.error);
    });
  } catch {
    memoryPointsFallback = memoryPointsFallback.filter((p) => p.id !== id);
  }
}

export async function clearProjectSurveyPoints(projectId: string): Promise<void> {
  try {
    const db = await openDb();
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE_POINTS, 'readwrite');
      const store = tx.objectStore(STORE_POINTS);
      const req = store.getAll();
      req.onsuccess = () => {
        const list = req.result as Partial<SurveyPoint>[];
        list.forEach((pt) => {
          if (pt.projectId === projectId && typeof pt.id === 'number') {
            store.delete(pt.id);
          }
        });
      };
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error);
    });
  } catch {
    memoryPointsFallback = memoryPointsFallback.filter((p) => p.projectId !== projectId);
  }
}

export async function clearAllSurveyPoints(): Promise<void> {
  try {
    const db = await openDb();
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE_POINTS, 'readwrite');
      const store = tx.objectStore(STORE_POINTS);
      const req = store.clear();
      req.onsuccess = () => resolve();
      req.onerror = () => reject(req.error);
    });
  } catch {
    memoryPointsFallback = [];
  }
}

const getDefaultSettings = (): SurveySettings => {
  const prefersDark =
    typeof window !== 'undefined' &&
    window.matchMedia('(prefers-color-scheme: dark)').matches;
  return {
    isDarkTheme: prefersDark,
    activeProjectId: undefined,
    projectTitle: '',
    surveyDateTime: formatLocalDateTimeInput(),
    startCoordinates: '',
    stations: [{ name: '', height: '' }],
    distoModel: 'CLASSIC',
  };
};

export function loadSurveySettings(): SurveySettings {
  const defaults = getDefaultSettings();
  try {
    const raw = localStorage.getItem(SETTINGS_KEY);
    if (!raw) return defaults;
    const parsed = JSON.parse(raw) as Partial<SurveySettings> & LegacyStationHolder;
    const savedDateTime =
      typeof parsed.surveyDateTime === 'string' &&
      parsed.surveyDateTime.trim().length > 0
        ? parsed.surveyDateTime
        : defaults.surveyDateTime;
    return {
      isDarkTheme: Boolean(parsed.isDarkTheme),
      activeProjectId:
        typeof parsed.activeProjectId === 'string' && parsed.activeProjectId.trim()
          ? parsed.activeProjectId
          : undefined,
      projectTitle:
        typeof parsed.projectTitle === 'string' ? parsed.projectTitle : '',
      surveyDateTime: savedDateTime,
      startCoordinates:
        typeof parsed.startCoordinates === 'string'
          ? parsed.startCoordinates
          : '',
      stations: normalizeStations(parsed),
      distoModel: parsed.distoModel === 'D5' ? 'D5' : 'CLASSIC',
    };
  } catch {
    return defaults;
  }
}

export function saveSurveySettings(settings: SurveySettings): void {
  try {
    localStorage.setItem(SETTINGS_KEY, JSON.stringify(settings));
  } catch {
    // ignore storage quota errors
  }
}

export function loadPhotoSource(): PhotoSource {
  try {
    return localStorage.getItem(PHOTO_SOURCE_KEY) === 'GALLERY'
      ? 'GALLERY'
      : 'CAMERA';
  } catch {
    return 'CAMERA';
  }
}

export function savePhotoSource(source: PhotoSource): void {
  try {
    localStorage.setItem(PHOTO_SOURCE_KEY, source);
  } catch {
    // ignore storage quota errors
  }
}

export function loadActiveProjectId(): string | null {
  try {
    return localStorage.getItem(ACTIVE_PROJECT_KEY);
  } catch {
    return null;
  }
}

export function saveActiveProjectId(projectId: string): void {
  try {
    localStorage.setItem(ACTIVE_PROJECT_KEY, projectId);
  } catch {
    // ignore storage quota errors
  }
}
