import { FirebaseApp, initializeApp } from 'firebase/app';
import {
  Auth,
  browserLocalPersistence,
  getAuth,
  getRedirectResult,
  GoogleAuthProvider,
  setPersistence,
  signInWithPopup,
  signInWithRedirect,
  signOut,
  User,
} from 'firebase/auth';
import {
  collection,
  deleteDoc,
  doc,
  Firestore,
  getDoc,
  getDocFromServer,
  getDocs,
  initializeFirestore,
  limit,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import firebaseConfig from '../firebase-applet-config.json';
import {
  CrosshairParams,
  DEFAULT_CROSSHAIR_PARAMS,
  DistoModel,
  PlanIndex,
  ProjectStatus,
  SurveyPoint,
  SurveyProject,
  SurveySettings,
  SurveyStation,
} from './types/survey';
import { normalizeStations } from './services/storage';

export const isFirebaseConfigured = Boolean(
  firebaseConfig.apiKey &&
    firebaseConfig.projectId &&
    firebaseConfig.projectId !== 'remixed-project-id',
);

const app: FirebaseApp | null = isFirebaseConfigured
  ? initializeApp(firebaseConfig)
  : null;

export const db: Firestore | null = app
  ? initializeFirestore(
      app,
      { experimentalAutoDetectLongPolling: true },
      firebaseConfig.firestoreDatabaseId || undefined,
    )
  : null;

export const auth: Auth | null = app ? getAuth(app) : null;
export const googleProvider = new GoogleAuthProvider();
googleProvider.addScope('email');
googleProvider.addScope('profile');
googleProvider.setCustomParameters({ prompt: 'select_account' });

if (auth) {
  void setPersistence(auth, browserLocalPersistence).catch(() => {
    // Ignore persistence errors in restricted browser contexts
  });
}

export enum OperationType {
  CREATE = 'create',
  UPDATE = 'update',
  DELETE = 'delete',
  LIST = 'list',
  GET = 'get',
  WRITE = 'write',
}

export interface FirestoreErrorInfo {
  error: string;
  operationType: OperationType;
  path: string | null;
  authInfo: {
    userId?: string | null;
    email?: string | null;
    emailVerified?: boolean | null;
    isAnonymous?: boolean | null;
    tenantId?: string | null;
    providerInfo?: {
      providerId?: string | null;
      email?: string | null;
    }[];
  };
}

export function handleFirestoreError(
  error: unknown,
  operationType: OperationType,
  path: string | null,
): never {
  const errInfo: FirestoreErrorInfo = {
    error: error instanceof Error ? error.message : String(error),
    authInfo: {
      userId: auth?.currentUser?.uid,
      email: auth?.currentUser?.email,
      emailVerified: auth?.currentUser?.emailVerified,
      isAnonymous: auth?.currentUser?.isAnonymous,
      tenantId: auth?.currentUser?.tenantId,
      providerInfo:
        auth?.currentUser?.providerData?.map((provider) => ({
          providerId: provider.providerId,
          email: provider.email,
        })) || [],
    },
    operationType,
    path,
  };
  console.error('Firestore Error: ', JSON.stringify(errInfo));
  throw new Error(JSON.stringify(errInfo));
}

let firestoreReachable: boolean | null = null;
let connectionCheckPromise: Promise<boolean> | null = null;

async function testConnection(): Promise<boolean> {
  if (!db) {
    firestoreReachable = false;
    return false;
  }
  try {
    await getDocFromServer(doc(db, 'test', 'connection'));
    firestoreReachable = true;
    return true;
  } catch (error) {
    if (
      error instanceof Error &&
      error.message.includes('the client is offline')
    ) {
      console.error('Please check your Firebase configuration.');
      firestoreReachable = false;
      return false;
    }
    // A server response such as permission-denied confirms Firestore is reachable.
    firestoreReachable = true;
    return true;
  }
}

export function waitForFirestoreReachable(): Promise<boolean> {
  if (!db) return Promise.resolve(false);
  if (firestoreReachable !== null) return Promise.resolve(firestoreReachable);
  if (!connectionCheckPromise) {
    connectionCheckPromise = testConnection();
  }
  return connectionCheckPromise;
}

if (typeof window !== 'undefined') {
  window.addEventListener('online', () => {
    if (firestoreReachable === false) {
      firestoreReachable = null;
      connectionCheckPromise = testConnection();
    }
  });
}

void waitForFirestoreReachable();

export function getGoogleAuthErrorMessage(error: unknown): string {
  const code =
    typeof error === 'object' &&
    error !== null &&
    'code' in error &&
    typeof (error as { code?: unknown }).code === 'string'
      ? (error as { code: string }).code
      : '';

  switch (code) {
    case 'auth/not-configured':
      return 'Firebase non ancora configurato: collega il nuovo progetto rilievo-nc100-app.';
    case 'auth/popup-closed-by-user':
    case 'auth/cancelled-popup-request':
      return 'Accesso con Google annullato.';
    case 'auth/popup-blocked':
      return 'Popup bloccato dal browser: abilita i popup per accedere con Google.';
    case 'auth/unauthorized-domain':
      return 'Dominio non ancora autorizzato in Firebase Authentication.';
    case 'auth/operation-not-allowed':
      return 'Provider Google non abilitato nella console Firebase.';
    case 'auth/network-request-failed':
      return 'Connessione assente: controlla la rete e riprova.';
    default:
      return 'Accesso Google non riuscito. Riprova.';
  }
}

export async function signInWithGoogle(): Promise<User> {
  if (!auth) {
    const err = new Error('Firebase not configured') as Error & { code: string };
    err.code = 'auth/not-configured';
    throw err;
  }
  // In Capacitor Android WebViews, signInWithPopup often fails with operation-not-allowed / auth/popup-blocked / action-not-permitted.
  // Use signInWithRedirect directly when running in a mobile WebView or non-standard browser popup context.
  const isMobileApp =
    typeof navigator !== 'undefined' &&
    (/capacitor|cordova|android|iphone|ipad|ipod/i.test(navigator.userAgent) ||
      (window as unknown as { Capacitor?: unknown }).Capacitor !== undefined);

  if (isMobileApp) {
    await signInWithRedirect(auth, googleProvider);
    const res = await getRedirectResult(auth);
    if (res && res.user) {
      return res.user;
    }
    return auth.currentUser ?? (await new Promise<User>((resolve, reject) => {
      const unsub = auth!.onAuthStateChanged((user) => {
        unsub();
        if (user) resolve(user);
        else reject(new Error('Auth redirect pending'));
      });
    }));
  }

  try {
    const result = await signInWithPopup(auth, googleProvider);
    return result.user;
  } catch (error: unknown) {
    const code =
      typeof error === 'object' && error !== null && 'code' in error
        ? String((error as { code?: unknown }).code)
        : '';
    if (
      code === 'auth/popup-blocked' ||
      code === 'auth/popup-closed-by-user' ||
      code === 'auth/cancelled-popup-request' ||
      code === 'auth/unauthorized-domain' ||
      code === 'auth/operation-not-allowed'
    ) {
      await signInWithRedirect(auth, googleProvider);
      const res = await getRedirectResult(auth);
      if (res && res.user) {
        return res.user;
      }
    }
    throw error;
  }
}

export async function signOutFirebase(): Promise<void> {
  if (!auth) return;
  await signOut(auth);
}

function clampCrosshairParams(p: CrosshairParams): CrosshairParams {
  return {
    xPct: Math.min(100, Math.max(0, Number.isFinite(p.xPct) ? p.xPct : 50)),
    yPct: Math.min(100, Math.max(0, Number.isFinite(p.yPct) ? p.yPct : 50)),
    scale: Math.min(3, Math.max(0.2, Number.isFinite(p.scale) ? p.scale : 1.2)),
    angleDeg: Math.min(
      180,
      Math.max(-180, Number.isFinite(p.angleDeg) ? p.angleDeg : 0),
    ),
  };
}

function sanitizeStr(val: string, maxLen: number): string {
  return val.slice(0, maxLen);
}

function sanitizeSafeId(val: string, fallback = 'proj_initial'): string {
  const clean = val.replace(/[^a-zA-Z0-9_-]/g, '_').slice(0, 128);
  return clean || fallback;
}

function sanitizeStations(stations: SurveyStation[] | undefined): SurveyStation[] {
  const list = stations && stations.length > 0 ? stations : [{ name: '', height: '' }];
  return list.slice(0, 20).map((st) => ({
    name: sanitizeStr(st.name ?? '', 160),
    height: sanitizeStr(st.height ?? '', 32),
    planIndex: st.planIndex === 2 ? 2 : 1,
    planParams: st.planParams ? clampCrosshairParams(st.planParams) : null,
  }));
}

function pointDocId(localId: number): string {
  return `pt_${localId}`;
}

export async function loadCloudProjects(uid: string): Promise<SurveyProject[]> {
  if (!db || !(await waitForFirestoreReachable())) return [];
  const path = `users/${uid}/projects`;
  try {
    const q = query(
      collection(db, path),
      where('ownerId', '==', uid),
      limit(100),
    );
    const snap = await getDocs(q);
    return snap.docs
      .map((d) => {
        const data = d.data();
        const status: ProjectStatus =
          data.status === 'CLOSED' ? 'CLOSED' : 'ACTIVE';
        return {
          id: typeof data.projectId === 'string' ? data.projectId : d.id,
          projectTitle:
            typeof data.projectTitle === 'string' ? data.projectTitle : '',
          surveyDateTime:
            typeof data.surveyDateTime === 'string' ? data.surveyDateTime : '',
          startCoordinates:
            typeof data.startCoordinates === 'string'
              ? data.startCoordinates
              : '',
          stations: normalizeStations(data),
          distoModel: (data.distoModel === 'D5' ? 'D5' : 'CLASSIC') as DistoModel,
          plan1ImgPath: null,
          plan2ImgPath: null,
          status,
          createdAtMillis: Number(data.createdAtMillis ?? Date.now()),
          updatedAtMillis: Number(data.updatedAtMillis ?? Date.now()),
        };
      })
      .sort((a, b) => b.updatedAtMillis - a.updatedAtMillis);
  } catch (error) {
    handleFirestoreError(error, OperationType.LIST, path);
  }
}

export async function saveOrUpdateCloudProject(
  uid: string,
  project: SurveyProject,
): Promise<void> {
  if (!db || !(await waitForFirestoreReachable())) return;
  const safeProjId = sanitizeSafeId(project.id);
  const path = `users/${uid}/projects/${safeProjId}`;
  const cleanStations = sanitizeStations(project.stations);
  try {
    const ref = doc(db, path);
    const snap = await getDoc(ref);
    if (snap.exists()) {
      await updateDoc(ref, {
        projectTitle: sanitizeStr(project.projectTitle, 160),
        surveyDateTime: sanitizeStr(project.surveyDateTime, 64),
        startCoordinates: sanitizeStr(project.startCoordinates, 96),
        stations: cleanStations,
        distoModel: project.distoModel,
        status: project.status,
        updatedAtMillis: Math.max(0, Math.round(project.updatedAtMillis)),
        updatedAt: serverTimestamp(),
      });
    } else {
      await setDoc(ref, {
        ownerId: uid,
        projectId: safeProjId,
        projectTitle: sanitizeStr(project.projectTitle, 160),
        surveyDateTime: sanitizeStr(project.surveyDateTime, 64),
        startCoordinates: sanitizeStr(project.startCoordinates, 96),
        stations: cleanStations,
        distoModel: project.distoModel,
        status: project.status,
        createdAtMillis: Math.max(0, Math.round(project.createdAtMillis)),
        updatedAtMillis: Math.max(0, Math.round(project.updatedAtMillis)),
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      });
    }
  } catch (error) {
    handleFirestoreError(error, OperationType.WRITE, path);
  }
}

export async function deleteCloudProject(
  uid: string,
  projectId: string,
  pointIds: number[],
): Promise<void> {
  if (!db || !(await waitForFirestoreReachable())) return;
  const safeProjId = sanitizeSafeId(projectId);
  const projPath = `users/${uid}/projects/${safeProjId}`;
  try {
    await deleteDoc(doc(db, projPath));
    if (pointIds.length > 0) {
      await clearCloudSurveyPoints(uid, pointIds);
    }
  } catch (error) {
    handleFirestoreError(error, OperationType.DELETE, projPath);
  }
}

export async function loadCloudSurveyPoints(
  uid: string,
): Promise<SurveyPoint[]> {
  if (!db || !(await waitForFirestoreReachable())) return [];
  const path = `users/${uid}/surveyPoints`;
  try {
    const q = query(
      collection(db, path),
      where('ownerId', '==', uid),
      limit(300),
    );
    const snap = await getDocs(q);
    return snap.docs
      .map((d) => {
        const data = d.data();
        const planIndex: PlanIndex = data.planIndex === 2 ? 2 : 1;
        return {
          id: Number(data.localId ?? 0),
          projectId:
            typeof data.projectId === 'string' && data.projectId
              ? data.projectId
              : 'proj_initial',
          timestampMillis: Number(data.timestampMillis ?? Date.now()),
          distoModel: (data.distoModel === 'D5' ? 'D5' : 'CLASSIC') as DistoModel,
          measure: typeof data.measure === 'string' ? data.measure : '',
          ha: typeof data.ha === 'string' ? data.ha : '',
          hd:
            typeof data.hd === 'string'
              ? data.hd
              : typeof data.measure === 'string'
                ? data.measure
                : '',
          vd: typeof data.vd === 'string' ? data.vd : '',
          screenImgPath: null,
          fromPoint: typeof data.fromPoint === 'string' ? data.fromPoint : '',
          toPoint: typeof data.toPoint === 'string' ? data.toPoint : '',
          prismHeight:
            typeof data.prismHeight === 'string' ? data.prismHeight : '',
          notes: typeof data.notes === 'string' ? data.notes : '',
          planIndex,
          planParams: data.planParams
            ? clampCrosshairParams(data.planParams as CrosshairParams)
            : null,
          refDaNotes: typeof data.refDaNotes === 'string' ? data.refDaNotes : '',
          refDaImgPath: null,
          refDaRawPath: null,
          refDaParams: data.refDaParams
            ? clampCrosshairParams(data.refDaParams as CrosshairParams)
            : { ...DEFAULT_CROSSHAIR_PARAMS },
          refAImgPath: null,
          refARawPath: null,
          refAParams: data.refAParams
            ? clampCrosshairParams(data.refAParams as CrosshairParams)
            : { ...DEFAULT_CROSSHAIR_PARAMS },
        };
      })
      .sort((a, b) =>
        a.timestampMillis !== b.timestampMillis
          ? a.timestampMillis - b.timestampMillis
          : a.id - b.id,
      );
  } catch (error) {
    handleFirestoreError(error, OperationType.LIST, path);
  }
}

export async function saveCloudSurveyPoint(
  uid: string,
  point: SurveyPoint,
): Promise<void> {
  if (!db || !(await waitForFirestoreReachable())) return;
  const docId = pointDocId(point.id);
  const path = `users/${uid}/surveyPoints/${docId}`;
  try {
    await setDoc(doc(db, path), {
      ownerId: uid,
      projectId: sanitizeSafeId(point.projectId),
      localId: point.id,
      timestampMillis: point.timestampMillis,
      distoModel: point.distoModel,
      measure: sanitizeStr(point.hd || point.measure, 32),
      ha: sanitizeStr(point.ha, 32),
      hd: sanitizeStr(point.hd, 32),
      vd: sanitizeStr(point.vd, 32),
      fromPoint: sanitizeStr(point.fromPoint, 200),
      toPoint: sanitizeStr(point.toPoint, 200),
      prismHeight: sanitizeStr(point.prismHeight, 32),
      notes: sanitizeStr(point.notes, 1000),
      planIndex: point.planIndex === 2 ? 2 : 1,
      planParams: point.planParams ? clampCrosshairParams(point.planParams) : null,
      refDaNotes: sanitizeStr(point.refDaNotes, 500),
      refDaParams: clampCrosshairParams(point.refDaParams),
      refAParams: clampCrosshairParams(point.refAParams),
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.CREATE, path);
  }
}

export async function updateCloudSurveyPoint(
  uid: string,
  point: SurveyPoint,
): Promise<void> {
  if (!db || !(await waitForFirestoreReachable())) return;
  const docId = pointDocId(point.id);
  const path = `users/${uid}/surveyPoints/${docId}`;
  try {
    await updateDoc(doc(db, path), {
      projectId: sanitizeSafeId(point.projectId),
      distoModel: point.distoModel,
      measure: sanitizeStr(point.hd || point.measure, 32),
      ha: sanitizeStr(point.ha, 32),
      hd: sanitizeStr(point.hd, 32),
      vd: sanitizeStr(point.vd, 32),
      fromPoint: sanitizeStr(point.fromPoint, 200),
      toPoint: sanitizeStr(point.toPoint, 200),
      prismHeight: sanitizeStr(point.prismHeight, 32),
      notes: sanitizeStr(point.notes, 1000),
      planIndex: point.planIndex === 2 ? 2 : 1,
      planParams: point.planParams ? clampCrosshairParams(point.planParams) : null,
      refDaNotes: sanitizeStr(point.refDaNotes, 500),
      refDaParams: clampCrosshairParams(point.refDaParams),
      refAParams: clampCrosshairParams(point.refAParams),
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.UPDATE, path);
  }
}

export async function deleteCloudSurveyPoint(
  uid: string,
  localId: number,
): Promise<void> {
  if (!db || !(await waitForFirestoreReachable())) return;
  const docId = pointDocId(localId);
  const path = `users/${uid}/surveyPoints/${docId}`;
  try {
    await deleteDoc(doc(db, path));
  } catch (error) {
    handleFirestoreError(error, OperationType.DELETE, path);
  }
}

export async function clearCloudSurveyPoints(
  uid: string,
  pointIds: number[],
): Promise<void> {
  if (!db || pointIds.length === 0 || !(await waitForFirestoreReachable())) return;
  const basePath = `users/${uid}/surveyPoints`;
  try {
    const batch = writeBatch(db);
    pointIds.slice(0, 400).forEach((id) => {
      batch.delete(doc(db, basePath, pointDocId(id)));
    });
    await batch.commit();
  } catch (error) {
    handleFirestoreError(error, OperationType.DELETE, basePath);
  }
}

export async function loadCloudSettings(
  uid: string,
): Promise<SurveySettings | null> {
  if (!db || !(await waitForFirestoreReachable())) return null;
  const path = `users/${uid}/settings/preferences`;
  try {
    const snap = await getDoc(doc(db, path));
    if (!snap.exists()) return null;
    const data = snap.data();
    return {
      activeProjectId:
        typeof data.activeProjectId === 'string' && data.activeProjectId
          ? data.activeProjectId
          : undefined,
      projectTitle:
        typeof data.projectTitle === 'string' ? data.projectTitle : '',
      surveyDateTime:
        typeof data.surveyDateTime === 'string' ? data.surveyDateTime : '',
      startCoordinates:
        typeof data.startCoordinates === 'string' ? data.startCoordinates : '',
      stations: normalizeStations(data),
      distoModel: (data.distoModel === 'D5' ? 'D5' : 'CLASSIC') as DistoModel,
      isDarkTheme: Boolean(data.isDarkTheme),
    };
  } catch (error) {
    handleFirestoreError(error, OperationType.GET, path);
  }
}

export async function saveCloudSettings(
  uid: string,
  settings: SurveySettings,
): Promise<void> {
  if (!db || !(await waitForFirestoreReachable())) return;
  const path = `users/${uid}/settings/preferences`;
  try {
    const ref = doc(db, path);
    const existingSnap = await getDoc(ref);
    const activeProjectId = settings.activeProjectId
      ? sanitizeSafeId(settings.activeProjectId)
      : undefined;
    const cleanStations = sanitizeStations(settings.stations);
    const payload: Record<string, unknown> = {
      ownerId: uid,
      projectTitle: sanitizeStr(settings.projectTitle, 160),
      surveyDateTime: sanitizeStr(settings.surveyDateTime, 64),
      startCoordinates: sanitizeStr(settings.startCoordinates, 96),
      stations: cleanStations,
      distoModel: settings.distoModel,
      isDarkTheme: Boolean(settings.isDarkTheme),
      updatedAt: serverTimestamp(),
    };
    if (activeProjectId) {
      payload.activeProjectId = activeProjectId;
    }
    if (existingSnap.exists()) {
      const updatePayload: Record<string, unknown> = {
        projectTitle: payload.projectTitle,
        surveyDateTime: payload.surveyDateTime,
        startCoordinates: payload.startCoordinates,
        stations: payload.stations,
        distoModel: payload.distoModel,
        isDarkTheme: payload.isDarkTheme,
        updatedAt: serverTimestamp(),
      };
      if (activeProjectId) {
        updatePayload.activeProjectId = activeProjectId;
      }
      await updateDoc(ref, updatePayload);
    } else {
      await setDoc(ref, payload);
    }
  } catch (error) {
    handleFirestoreError(error, OperationType.WRITE, path);
  }
}
