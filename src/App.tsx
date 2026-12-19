import { ChangeEvent, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { onAuthStateChanged, User } from 'firebase/auth';
import { Camera, Settings, Table2 } from 'lucide-react';
import { AccountSettingsView } from './components/AccountSettingsView';
import { CameraCaptureModal } from './components/CameraCaptureModal';
import { CapturePane } from './components/CapturePane';
import { CrosshairEditorModal } from './components/CrosshairEditorModal';
import { PhotoPreviewModal } from './components/PhotoPreviewModal';
import { PlanPointModal } from './components/PlanPointModal';
import { ProjectsBottomBar } from './components/ProjectsBottomBar';
import { ProjectsManagerModal } from './components/ProjectsManagerModal';
import { SurveyHeader, HeaderUserProfile } from './components/SurveyHeader';
import { TableAndExportPane } from './components/TableAndExportPane';
import {
  auth,
  clearCloudSurveyPoints,
  deleteCloudProject,
  deleteCloudSurveyPoint,
  getGoogleAuthErrorMessage,
  loadCloudProjects,
  loadCloudSettings,
  loadCloudSurveyPoints,
  saveCloudSettings,
  saveCloudSurveyPoint,
  saveOrUpdateCloudProject,
  signInWithGoogle,
  signOutFirebase,
  updateCloudSurveyPoint,
  waitForFirestoreReachable,
} from './firebase';
import { renderBurnedCrosshairDataUrl } from './services/crosshairRenderer';
import { extractTotalStationReading } from './services/distoOcrProcessor';
import { exportSurveyFile } from './services/exportManager';
import { normalizeImageFileToJpeg } from './services/imageUtils';
import {
  bootstrapWorkspaceStorage,
  clearProjectSurveyPoints,
  createNewProjectObject,
  deleteProject,
  deleteSurveyPoint,
  getAllProjects,
  getAllSurveyPoints,
  insertSurveyPoint,
  loadPhotoSource,
  loadSurveySettings,
  saveActiveProjectId,
  savePhotoSource,
  saveProject,
  saveSurveySettings,
  updateSurveyPoint,
} from './services/storage';
import {
  computePointRelGroundElevation,
  computeSurveyGeometry,
  formatRelGroundQuotaLabel,
  formatStationGroundQuotaLabel,
} from './services/surveyGeometry';
import { VoiceDictationController } from './services/voiceDictation';
import {
  CameraCaptureMode,
  CrosshairEditTarget,
  CrosshairParams,
  DEFAULT_CROSSHAIR_PARAMS,
  DistoModel,
  ExportFormat,
  formatLocalDateTimeInput,
  getPlanImageAt,
  getProjectPlans,
  INITIAL_DRAFT_STATE,
  MAX_PLAN_COUNT,
  normalizePlanIndex,
  PhotoSource,
  PlanEditTarget,
  PlanIndex,
  SurveyDraftState,
  SurveyPoint,
  SurveyProject,
  SurveySettings,
  SurveyStation,
  VoiceField,
} from './types/survey';

function getDefaultFromPoint(stations: SurveyStation[]): string {
  for (let i = stations.length - 1; i >= 0; i--) {
    const name = stations[i]?.name.trim() ?? '';
    const height = stations[i]?.height.trim() ?? '';
    if (name || height) {
      return name || `STAZIONE ${i + 1}`;
    }
  }
  return '';
}

type GalleryTarget = 'SCREEN' | 'REF_DA' | 'REF_A' | `PLAN_${number}`;

interface PhotoPreviewState {
  path: string;
  title: string;
}

export function App() {
  const [projects, setProjects] = useState<SurveyProject[]>(() => [
    createNewProjectObject({ id: 'proj_initial' }),
  ]);
  const [activeProjectId, setActiveProjectId] = useState<string>('proj_initial');
  const [allPoints, setAllPoints] = useState<SurveyPoint[]>([]);
  const [settings, setSettings] = useState<SurveySettings>(() => loadSurveySettings());
  const [photoSource, setPhotoSourceState] = useState<PhotoSource>(() =>
    loadPhotoSource(),
  );
  const [authUser, setAuthUser] = useState<User | null>(null);
  const [authReady, setAuthReady] = useState(false);
  const [isAuthBusy, setIsAuthBusy] = useState(false);
  const [draft, setDraft] = useState<SurveyDraftState>(INITIAL_DRAFT_STATE);
  const [isOcrRunning, setIsOcrRunning] = useState(false);
  const [isExporting, setIsExporting] = useState(false);
  const [listeningField, setListeningField] = useState<VoiceField | null>(null);
  const [isLocating, setIsLocating] = useState(false);
  const [selectedTab, setSelectedTab] = useState<0 | 1 | 2>(0);
  const [isSettingsOpen, setIsSettingsOpen] = useState(false);
  const [isProjectsModalOpen, setIsProjectsModalOpen] = useState(false);
  const [activeCameraMode, setActiveCameraMode] = useState<CameraCaptureMode | null>(null);
  const [crosshairTarget, setCrosshairTarget] = useState<CrosshairEditTarget | null>(null);
  const [planEditTarget, setPlanEditTarget] = useState<PlanEditTarget | null>(null);
  const [previewPhoto, setPreviewPhoto] = useState<PhotoPreviewState | null>(null);
  const [toastMessage, setToastMessage] = useState<string | null>(null);

  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const pendingGalleryTargetRef = useRef<GalleryTarget>('SCREEN');
  const voiceControllerRef = useRef<VoiceDictationController | null>(null);
  const toastTimerRef = useRef<number | null>(null);
  const cloudSettingsTimerRef = useRef<number | null>(null);
  const cloudProjectTimerRef = useRef<number | null>(null);
  const storageBootstrappedRef = useRef(false);
  const fromPointManualRef = useRef(false);
  const skipNextCloudSettingsSyncRef = useRef(true);

  const activeProject = useMemo(
    () => projects.find((p) => p.id === activeProjectId) ?? projects[0],
    [projects, activeProjectId],
  );

  const points = useMemo(
    () => allPoints.filter((pt) => pt.projectId === activeProject.id),
    [allPoints, activeProject.id],
  );

  const surveyGeometry = useMemo(
    () => computeSurveyGeometry(points, activeProject.stations),
    [points, activeProject.stations],
  );

  const computedStationGrounds = useMemo(
    () => surveyGeometry.stations.map((s) => s.z),
    [surveyGeometry.stations],
  );

  const pointCountsByProject = useMemo(() => {
    const counts: Record<string, number> = {};
    allPoints.forEach((pt) => {
      counts[pt.projectId] = (counts[pt.projectId] ?? 0) + 1;
    });
    return counts;
  }, [allPoints]);

  const notifyMessage = useCallback((message: string) => {
    setToastMessage(message);
    if (toastTimerRef.current !== null) {
      window.clearTimeout(toastTimerRef.current);
    }
    toastTimerRef.current = window.setTimeout(() => {
      setToastMessage(null);
      toastTimerRef.current = null;
    }, 3600);
  }, []);

  const updateActiveProject = useCallback(
    (updater: (prev: SurveyProject) => SurveyProject, syncCloud = true) => {
      let updatedSnapshot: SurveyProject | null = null;
      setProjects((prevList) =>
        prevList.map((proj) => {
          if (proj.id !== activeProject.id) return proj;
          updatedSnapshot = {
            ...updater(proj),
            updatedAtMillis: Date.now(),
          };
          return updatedSnapshot;
        }),
      );

      if (updatedSnapshot) {
        const toSave: SurveyProject = updatedSnapshot;
        void saveProject(toSave);

        if (syncCloud && authReady && authUser) {
          if (cloudProjectTimerRef.current !== null) {
            window.clearTimeout(cloudProjectTimerRef.current);
          }
          const uid = authUser.uid;
          cloudProjectTimerRef.current = window.setTimeout(() => {
            void saveOrUpdateCloudProject(uid, toSave).catch((err) => {
              console.error('Cloud project save failed:', err);
            });
          }, 900);
        }
      }
    },
    [activeProject.id, authReady, authUser],
  );

  const captureStartCoordinates = useCallback(
    (quiet: boolean, targetProjectId?: string) => {
      if (typeof navigator === 'undefined' || !('geolocation' in navigator)) {
        if (!quiet) {
          notifyMessage('Geolocalizzazione non supportata da questo browser.');
        }
        return;
      }

      setIsLocating(true);
      navigator.geolocation.getCurrentPosition(
        (pos) => {
          const formatted = `${pos.coords.latitude.toFixed(6)}, ${pos.coords.longitude.toFixed(6)}`;
          const projIdToUpdate = targetProjectId ?? activeProject.id;
          setProjects((prev) =>
            prev.map((p) => {
              if (p.id !== projIdToUpdate) return p;
              const nextProj = {
                ...p,
                startCoordinates: formatted,
                updatedAtMillis: Date.now(),
              };
              void saveProject(nextProj);
              return nextProj;
            }),
          );
          setSettings((prev) => ({ ...prev, startCoordinates: formatted }));
          setIsLocating(false);
          if (!quiet) {
            const acc = Number.isFinite(pos.coords.accuracy)
              ? ` (±${Math.round(pos.coords.accuracy)} m)`
              : '';
            notifyMessage(`Coordinate acquisite: ${formatted}${acc}`);
          }
        },
        (err) => {
          setIsLocating(false);
          if (quiet) return;
          switch (err.code) {
            case err.PERMISSION_DENIED:
              notifyMessage(
                'Permesso posizione negato: abilita il GPS o inserisci a mano.',
              );
              break;
            case err.POSITION_UNAVAILABLE:
              notifyMessage('Posizione GPS non disponibile al momento.');
              break;
            case err.TIMEOUT:
              notifyMessage('Timeout GPS: riprova all’aperto o inserisci a mano.');
              break;
            default:
              notifyMessage('Impossibile rilevare le coordinate GPS.');
          }
        },
        {
          enableHighAccuracy: true,
          timeout: 10000,
          maximumAge: 60000,
        },
      );
    },
    [activeProject.id, notifyMessage],
  );

  useEffect(() => {
    let active = true;
    voiceControllerRef.current = new VoiceDictationController();

    bootstrapWorkspaceStorage().then(
      ({ projects: loadedProjects, activeProject: loadedActive, allPoints: loadedPoints }) => {
        if (!active) return;
        storageBootstrappedRef.current = true;
        skipNextCloudSettingsSyncRef.current = true;
        setProjects(loadedProjects);
        setActiveProjectId(loadedActive.id);
        setAllPoints(loadedPoints);
        setSettings((prev) => ({
          ...prev,
          activeProjectId: loadedActive.id,
          projectTitle: loadedActive.projectTitle,
          surveyDateTime: loadedActive.surveyDateTime,
          startCoordinates: loadedActive.startCoordinates,
          stations: loadedActive.stations,
          distoModel: loadedActive.distoModel,
        }));
        fromPointManualRef.current = false;
        const defaultFrom = getDefaultFromPoint(loadedActive.stations);
        if (defaultFrom) {
          setDraft((prev) => ({ ...prev, fromPoint: defaultFrom }));
        }
        if (!loadedActive.startCoordinates.trim()) {
          captureStartCoordinates(true, loadedActive.id);
        }
      },
    );

    let unsubAuth: (() => void) | undefined;
    if (auth) {
      unsubAuth = onAuthStateChanged(auth, (user) => {
        setAuthUser(user);
        setAuthReady(true);
      });
    } else {
      setAuthReady(true);
    }

    return () => {
      active = false;
      unsubAuth?.();
      voiceControllerRef.current?.stopListening();
      if (toastTimerRef.current !== null) {
        window.clearTimeout(toastTimerRef.current);
      }
      if (cloudSettingsTimerRef.current !== null) {
        window.clearTimeout(cloudSettingsTimerRef.current);
      }
      if (cloudProjectTimerRef.current !== null) {
        window.clearTimeout(cloudProjectTimerRef.current);
      }
    };
  }, [captureStartCoordinates]);

  useEffect(() => {
    if (!authReady || !authUser) return;
    let active = true;

    async function syncFromCloud(uid: string) {
      try {
        const reachable = await waitForFirestoreReachable();
        if (!active) return;
        if (!reachable) {
          notifyMessage(
            'Cloud Firestore non trovato su rilievo-nc100-app o offline: salvataggio attivo in locale.',
          );
          return;
        }
        const [cloudSettings, cloudProjects, cloudPoints, localProjects, localPoints] =
          await Promise.all([
            loadCloudSettings(uid),
            loadCloudProjects(uid),
            loadCloudSurveyPoints(uid),
            getAllProjects(),
            getAllSurveyPoints(),
          ]);
        if (!active) return;

        // Merge projects (preserving local floor plan images)
        const localProjById = new Map(localProjects.map((p) => [p.id, p]));
        const cloudProjIds = new Set(cloudProjects.map((p) => p.id));

        const mergedProjects = await Promise.all(
          cloudProjects.map(async (cp) => {
            const lp = localProjById.get(cp.id);
            if (lp) {
              const chosen =
                lp.updatedAtMillis >= cp.updatedAtMillis
                  ? lp
                  : {
                      ...cp,
                      plan1ImgPath: lp.plan1ImgPath,
                      plan2ImgPath: lp.plan2ImgPath,
                      planImgPaths: getProjectPlans(lp),
                    };
              await saveProject(chosen);
              return chosen;
            }
            await saveProject(cp);
            return cp;
          }),
        );

        const localOnlyProjects = localProjects.filter((lp) => !cloudProjIds.has(lp.id));
        if (localOnlyProjects.length > 0) {
          await Promise.all(
            localOnlyProjects.map((lp) =>
              saveOrUpdateCloudProject(uid, lp).catch((err) => {
                console.error('Failed to upload local project:', err);
              }),
            ),
          );
        }

        const combinedProjects = [...mergedProjects, ...localOnlyProjects].sort(
          (a, b) => b.updatedAtMillis - a.updatedAtMillis,
        );

        // Merge points
        const localById = new Map(localPoints.map((p) => [p.id, p]));
        const cloudIds = new Set(cloudPoints.map((cp) => cp.id));

        const mergedCloudPoints = await Promise.all(
          cloudPoints.map(async (cp) => {
            const local = localById.get(cp.id);
            if (local) {
              return {
                ...cp,
                screenImgPath: local.screenImgPath,
                refDaImgPath: local.refDaImgPath,
                refDaRawPath: local.refDaRawPath,
                refAImgPath: local.refAImgPath,
                refARawPath: local.refARawPath,
              };
            }
            await updateSurveyPoint(cp);
            return cp;
          }),
        );

        const localOnlyPoints = localPoints.filter((lp) => !cloudIds.has(lp.id));
        if (localOnlyPoints.length > 0) {
          await Promise.all(
            localOnlyPoints.map((lp) =>
              saveCloudSurveyPoint(uid, lp).catch((err) => {
                console.error('Failed to upload local point:', err);
              }),
            ),
          );
        }

        const combinedPoints = [...mergedCloudPoints, ...localOnlyPoints].sort((a, b) => {
          if (a.timestampMillis !== b.timestampMillis) {
            return a.timestampMillis - b.timestampMillis;
          }
          return a.id - b.id;
        });

        if (active) {
          if (combinedProjects.length > 0) {
            setProjects(combinedProjects);
          }
          if (combinedPoints.length > 0) {
            setAllPoints(combinedPoints);
          }
          if (cloudSettings) {
            skipNextCloudSettingsSyncRef.current = true;
            setSettings((prev) => ({
              ...prev,
              isDarkTheme: cloudSettings.isDarkTheme,
            }));
          } else {
            await saveCloudSettings(uid, loadSurveySettings());
          }
        }
      } catch (err) {
        console.error('Cloud sync error:', err);
      }
    }

    void syncFromCloud(authUser.uid);
    return () => {
      active = false;
    };
  }, [authReady, authUser, notifyMessage]);

  useEffect(() => {
    saveSurveySettings(settings);
    if (settings.isDarkTheme) {
      document.documentElement.classList.add('dark');
    } else {
      document.documentElement.classList.remove('dark');
    }

    if (authReady && authUser && storageBootstrappedRef.current) {
      if (skipNextCloudSettingsSyncRef.current) {
        skipNextCloudSettingsSyncRef.current = false;
        return;
      }
      if (cloudSettingsTimerRef.current !== null) {
        window.clearTimeout(cloudSettingsTimerRef.current);
      }
      const uid = authUser.uid;
      cloudSettingsTimerRef.current = window.setTimeout(() => {
        void saveCloudSettings(uid, settings).catch((err) => {
          console.error('Failed to sync settings:', err);
        });
      }, 1200);
    }
  }, [settings, authReady, authUser]);

  const handleSignIn = async () => {
    if (isAuthBusy) return;
    setIsAuthBusy(true);
    try {
      const user = await signInWithGoogle();
      notifyMessage(`Connesso come ${user.email ?? user.displayName ?? 'utente Google'}`);
    } catch (error) {
      notifyMessage(getGoogleAuthErrorMessage(error));
    } finally {
      setIsAuthBusy(false);
    }
  };

  const handleSignOut = async () => {
    try {
      await signOutFirebase();
      notifyMessage('Disconnesso dal cloud.');
    } catch {
      notifyMessage('Errore durante la disconnessione.');
    }
  };

  const setProjectTitle = (projectTitle: string) => {
    setSettings((prev) => ({ ...prev, projectTitle }));
    updateActiveProject((p) => ({ ...p, projectTitle }));
  };

  const setSurveyDateTime = (surveyDateTime: string) => {
    setSettings((prev) => ({ ...prev, surveyDateTime }));
    updateActiveProject((p) => ({ ...p, surveyDateTime }));
  };

  const refreshSurveyDateTime = () => {
    const now = formatLocalDateTimeInput();
    setSurveyDateTime(now);
    notifyMessage('Data e ora rilievo aggiornate.');
  };

  const setStartCoordinates = (startCoordinates: string) => {
    setSettings((prev) => ({ ...prev, startCoordinates }));
    updateActiveProject((p) => ({ ...p, startCoordinates }));
  };

  const handleStationChanged = (index: number, patch: Partial<SurveyStation>) => {
    const nextStations = activeProject.stations.map((st, idx) =>
      idx === index ? { ...st, ...patch } : st,
    );
    setSettings((prev) => ({ ...prev, stations: nextStations }));
    updateActiveProject((p) => ({ ...p, stations: nextStations }));
    if (!fromPointManualRef.current) {
      setDraft((prev) => ({
        ...prev,
        fromPoint: getDefaultFromPoint(nextStations),
      }));
    }
  };

  const handleAddStation = () => {
    if (activeProject.stations.length >= 20) return;
    const nextStations: SurveyStation[] = [
      ...activeProject.stations,
      { name: '', height: '' },
    ];
    setSettings((prev) => ({ ...prev, stations: nextStations }));
    updateActiveProject((p) => ({ ...p, stations: nextStations }));
  };

  const handleRemoveStation = (index: number) => {
    if (index <= 0 || activeProject.stations.length <= 1) return;
    const nextStations = activeProject.stations.filter((_, idx) => idx !== index);
    setSettings((prev) => ({ ...prev, stations: nextStations }));
    updateActiveProject((p) => ({ ...p, stations: nextStations }));
    if (!fromPointManualRef.current) {
      setDraft((prev) => ({
        ...prev,
        fromPoint: getDefaultFromPoint(nextStations),
      }));
    }
  };

  const setDistoModel = (distoModel: DistoModel) => {
    setSettings((prev) => ({ ...prev, distoModel }));
    updateActiveProject((p) => ({ ...p, distoModel }));
  };

  const setPhotoSource = (source: PhotoSource) => {
    setPhotoSourceState(source);
    savePhotoSource(source);
  };

  const toggleDarkTheme = () => {
    setSettings((prev) => ({ ...prev, isDarkTheme: !prev.isDarkTheme }));
  };

  const handleSelectProject = (projectId: string, unlockIfClosed = false) => {
    const target = projects.find((p) => p.id === projectId);
    if (!target) return;

    let finalProj = target;
    if (unlockIfClosed && target.status === 'CLOSED') {
      finalProj = { ...target, status: 'ACTIVE', updatedAtMillis: Date.now() };
      setProjects((prev) => prev.map((p) => (p.id === projectId ? finalProj : p)));
      void saveProject(finalProj);
      if (authUser) {
        void saveOrUpdateCloudProject(authUser.uid, finalProj).catch((err) => {
          console.error('Failed to unlock project in cloud:', err);
        });
      }
    }

    setActiveProjectId(finalProj.id);
    saveActiveProjectId(finalProj.id);
    setSettings((prev) => ({
      ...prev,
      activeProjectId: finalProj.id,
      projectTitle: finalProj.projectTitle,
      surveyDateTime: finalProj.surveyDateTime,
      startCoordinates: finalProj.startCoordinates,
      stations: finalProj.stations,
      distoModel: finalProj.distoModel,
    }));
    fromPointManualRef.current = false;
    setDraft({
      ...INITIAL_DRAFT_STATE,
      fromPoint: getDefaultFromPoint(finalProj.stations),
      refDaParams: { ...DEFAULT_CROSSHAIR_PARAMS },
      refAParams: { ...DEFAULT_CROSSHAIR_PARAMS },
    });
    notifyMessage(
      finalProj.status === 'CLOSED'
        ? `Aperto progetto "${finalProj.projectTitle.trim() || 'Senza nome'}" (sola lettura)`
        : `Progetto attivo: "${finalProj.projectTitle.trim() || 'Senza nome'}"`,
    );
  };

  const handleFinishProject = () => {
    if (activeProject.status === 'CLOSED') return;
    const closedProj: SurveyProject = {
      ...activeProject,
      status: 'CLOSED',
      updatedAtMillis: Date.now(),
    };
    setProjects((prev) => prev.map((p) => (p.id === closedProj.id ? closedProj : p)));
    void saveProject(closedProj);
    if (authUser) {
      void saveOrUpdateCloudProject(authUser.uid, closedProj).catch((err) => {
        console.error('Cloud close project failed:', err);
      });
    }
    notifyMessage(
      'Progetto chiuso e salvato in memoria. Puoi riaprirlo o avviare un nuovo progetto.',
    );
  };

  const handleCreateNewProject = () => {
    const newProj = createNewProjectObject({
      distoModel: settings.distoModel,
      surveyDateTime: formatLocalDateTimeInput(),
      startCoordinates: '',
      stations: [{ name: '', height: '' }],
    });
    setProjects((prev) => [newProj, ...prev]);
    setActiveProjectId(newProj.id);
    saveActiveProjectId(newProj.id);
    setSettings((prev) => ({
      ...prev,
      activeProjectId: newProj.id,
      projectTitle: '',
      surveyDateTime: newProj.surveyDateTime,
      startCoordinates: '',
      stations: newProj.stations,
    }));
    fromPointManualRef.current = false;
    setDraft({
      ...INITIAL_DRAFT_STATE,
      refDaParams: { ...DEFAULT_CROSSHAIR_PARAMS },
      refAParams: { ...DEFAULT_CROSSHAIR_PARAMS },
    });
    void saveProject(newProj);
    if (authUser) {
      void saveOrUpdateCloudProject(authUser.uid, newProj).catch((err) => {
        console.error('Cloud create project failed:', err);
      });
    }
    captureStartCoordinates(true, newProj.id);
    notifyMessage('Nuovo progetto creato!');
  };

  const handleDeleteProjectById = async (projectIdToDelete: string) => {
    const ptsToDelete = allPoints
      .filter((pt) => pt.projectId === projectIdToDelete)
      .map((pt) => pt.id);

    await deleteProject(projectIdToDelete);
    if (authUser) {
      void deleteCloudProject(authUser.uid, projectIdToDelete, ptsToDelete).catch((err) => {
        console.error('Cloud delete project failed:', err);
      });
    }

    const remainingProjects = projects.filter((p) => p.id !== projectIdToDelete);
    setAllPoints((prev) => prev.filter((pt) => pt.projectId !== projectIdToDelete));

    let nextStations: SurveyStation[] = [{ name: '', height: '' }];
    if (remainingProjects.length === 0) {
      const replacement = createNewProjectObject({
        distoModel: settings.distoModel,
        surveyDateTime: formatLocalDateTimeInput(),
      });
      await saveProject(replacement);
      if (authUser) {
        void saveOrUpdateCloudProject(authUser.uid, replacement).catch(() => {});
      }
      setProjects([replacement]);
      setActiveProjectId(replacement.id);
      saveActiveProjectId(replacement.id);
      nextStations = replacement.stations;
      setSettings((prev) => ({
        ...prev,
        activeProjectId: replacement.id,
        projectTitle: '',
        surveyDateTime: replacement.surveyDateTime,
        startCoordinates: '',
        stations: replacement.stations,
      }));
      captureStartCoordinates(true, replacement.id);
    } else {
      setProjects(remainingProjects);
      if (projectIdToDelete === activeProject.id) {
        const nextActive = remainingProjects[0];
        setActiveProjectId(nextActive.id);
        saveActiveProjectId(nextActive.id);
        nextStations = nextActive.stations;
        setSettings((prev) => ({
          ...prev,
          activeProjectId: nextActive.id,
          projectTitle: nextActive.projectTitle,
          surveyDateTime: nextActive.surveyDateTime,
          startCoordinates: nextActive.startCoordinates,
          stations: nextActive.stations,
          distoModel: nextActive.distoModel,
        }));
      } else {
        nextStations = activeProject.stations;
      }
    }

    fromPointManualRef.current = false;
    setDraft({
      ...INITIAL_DRAFT_STATE,
      fromPoint: getDefaultFromPoint(nextStations),
      refDaParams: { ...DEFAULT_CROSSHAIR_PARAMS },
      refAParams: { ...DEFAULT_CROSSHAIR_PARAMS },
    });
    notifyMessage('Progetto eliminato.');
  };

  const runOcrOnDataUrl = async (dataUrl: string, model: DistoModel) => {
    setIsOcrRunning(true);
    try {
      const detected = await extractTotalStationReading(dataUrl, model);
      const hasAny = Boolean(detected.ha || detected.hd || detected.vd);
      if (hasAny) {
        setDraft((prev) => ({
          ...prev,
          ha: detected.ha || prev.ha,
          hd: detected.hd || prev.hd,
          vd: detected.vd || prev.vd,
          measure: detected.hd || prev.measure,
        }));
        const parts = [
          detected.vd ? `VD ${detected.vd} m` : '',
          detected.ha ? `HA ${detected.ha}` : '',
          detected.hd ? `HD ${detected.hd} m` : '',
        ].filter(Boolean);
        notifyMessage(`OCR rilevato: ${parts.join(' · ')}`);
      } else {
        notifyMessage('Valori non rilevati chiaramente: inseriscili a mano.');
      }
    } catch {
      notifyMessage('OCR non riuscito: inserisci i valori manualmente.');
    } finally {
      setIsOcrRunning(false);
    }
  };

  const handleScreenPhotoReady = async (dataUrl: string) => {
    setDraft((prev) => ({ ...prev, screenImgPath: dataUrl }));
    await runOcrOnDataUrl(dataUrl, settings.distoModel);
  };

  const handleReferencePhotoReady = (
    isDa: boolean,
    rawDataUrl: string,
    initialParams: CrosshairParams = { ...DEFAULT_CROSSHAIR_PARAMS },
  ) => {
    setCrosshairTarget({
      isDa,
      rawPath: rawDataUrl,
      initialParams,
    });
  };

  const activePlans = useMemo(
    () => getProjectPlans(activeProject),
    [activeProject],
  );

  const handlePlanPhotoReady = (planNum: number, dataUrl: string) => {
    const idx = Math.max(1, Math.trunc(planNum));
    updateActiveProject((proj) => {
      const next = [...getProjectPlans(proj)];
      while (next.length < idx) next.push(null);
      next[idx - 1] = dataUrl;
      return {
        ...proj,
        planImgPaths: next,
        plan1ImgPath: next[0] ?? null,
        plan2ImgPath: next[1] ?? null,
      };
    });
    notifyMessage(`Planimetria ${idx} caricata!`);
  };

  const launchGallery = (target: GalleryTarget) => {
    pendingGalleryTargetRef.current = target;
    if (fileInputRef.current) {
      fileInputRef.current.value = '';
      fileInputRef.current.click();
    }
  };

  const handleCapturePlan = (planNum: number) => {
    const mode: `PLAN_${number}` = `PLAN_${planNum}`;
    if (photoSource === 'GALLERY') {
      launchGallery(mode);
    } else {
      setActiveCameraMode(mode);
    }
  };

  const handleRemovePlan = (planNum: number) => {
    const idx = Math.max(1, Math.trunc(planNum));
    updateActiveProject((proj) => {
      const next = [...getProjectPlans(proj)];
      if (idx - 1 < next.length) next[idx - 1] = null;
      return {
        ...proj,
        planImgPaths: next,
        plan1ImgPath: next[0] ?? null,
        plan2ImgPath: next[1] ?? null,
      };
    });
    notifyMessage(`Planimetria ${idx} rimossa.`);
  };

  const handleAddPlan = () => {
    let addedNum = activePlans.length + 1;
    if (activePlans.length >= MAX_PLAN_COUNT) {
      notifyMessage(`Massimo ${MAX_PLAN_COUNT} planimetrie per progetto.`);
      return;
    }
    updateActiveProject((proj) => {
      const next = [...getProjectPlans(proj)];
      if (next.length >= MAX_PLAN_COUNT) return proj;
      next.push(null);
      addedNum = next.length;
      return {
        ...proj,
        planImgPaths: next,
        plan1ImgPath: next[0] ?? null,
        plan2ImgPath: next[1] ?? null,
      };
    });
    notifyMessage(`Planimetria ${addedNum} aggiunta.`);
  };

  const handleRemovePlanSlot = (planNum: number) => {
    if (planNum <= 2) return;
    const targetIdx = Math.trunc(planNum);
    updateActiveProject((proj) => {
      const current = getProjectPlans(proj);
      if (targetIdx > current.length || current.length <= 2) return proj;
      const next = current.filter((_, i) => i + 1 !== targetIdx);
      const nextStations = proj.stations.map((st) => {
        const sPlan = normalizePlanIndex(st.planIndex);
        if (sPlan === targetIdx) return { ...st, planIndex: 1, planParams: null };
        if (sPlan > targetIdx) return { ...st, planIndex: sPlan - 1 };
        return st;
      });
      return {
        ...proj,
        stations: nextStations,
        planImgPaths: next,
        plan1ImgPath: next[0] ?? null,
        plan2ImgPath: next[1] ?? null,
      };
    });
    // Adjust draft planIndex cleanly
    setDraft((prev) => {
      if (prev.planIndex === targetIdx) {
        return { ...prev, planIndex: Math.max(1, targetIdx - 1), planParams: null };
      }
      if (prev.planIndex > targetIdx) {
        return { ...prev, planIndex: prev.planIndex - 1 };
      }
      return prev;
    });
    // Adjust any points referencing this or higher plan index
    const toUpdate = points.filter((pt) => pt.planIndex >= targetIdx);
    toUpdate.forEach((pt) => {
      const updatedPt: SurveyPoint =
        pt.planIndex === targetIdx
          ? { ...pt, planIndex: 1, planParams: null }
          : { ...pt, planIndex: pt.planIndex - 1 };
      void handleUpdatePoint(updatedPt);
    });
    notifyMessage(`Riga Planimetria ${targetIdx} eliminata.`);
  };

  const handleGalleryFileChange = async (e: ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const target = pendingGalleryTargetRef.current;

    try {
      const maxDim =
        target === 'SCREEN'
          ? 1280
          : target.startsWith('PLAN_')
            ? 2048
            : 1440;
      const dataUrl = await normalizeImageFileToJpeg(file, maxDim, 0.88);
      if (target === 'SCREEN') {
        await handleScreenPhotoReady(dataUrl);
      } else if (target === 'REF_DA') {
        handleReferencePhotoReady(true, dataUrl);
      } else if (target === 'REF_A') {
        handleReferencePhotoReady(false, dataUrl);
      } else if (target.startsWith('PLAN_')) {
        const num = Number(target.slice(5)) || 1;
        handlePlanPhotoReady(num, dataUrl);
      }
    } catch {
      notifyMessage('Impossibile leggere la foto selezionata.');
    }
  };

  const handleToggleVoice = (field: VoiceField) => {
    const voice = voiceControllerRef.current;
    if (!voice) return;

    if (listeningField === field) {
      voice.stopListening();
      setListeningField(null);
      return;
    }

    setListeningField(field);
    voice.startListening({
      onResult: (text) => {
        const clean = text.trim();
        if (!clean) return;
        setDraft((prev) => {
          if (field === 'FROM_POINT') {
            fromPointManualRef.current = true;
            const p = prev.fromPoint.trim();
            return { ...prev, fromPoint: p ? `${p} ${clean}` : clean };
          }
          if (field === 'TO_POINT') {
            const p = prev.toPoint.trim();
            return { ...prev, toPoint: p ? `${p} ${clean}` : clean };
          }
          const p = prev.notes.trim();
          return { ...prev, notes: p ? `${p} ${clean}` : clean };
        });
        notifyMessage(`Dettato: "${clean}"`);
      },
      onError: (err) => notifyMessage(err),
      onEnded: () => setListeningField(null),
    });
  };

  const handleCopyLastToPoint = () => {
    const lastTo = points.at(-1)?.toPoint.trim() ?? '';
    if (!lastTo) {
      notifyMessage("Nessun 'Punto rilevato' precedente disponibile.");
      return;
    }
    fromPointManualRef.current = true;
    setDraft((prev) => ({ ...prev, fromPoint: lastTo }));
    notifyMessage(`Copiato "${lastTo}" in Misura da punto.`);
  };

  const handleRerunOcr = () => {
    if (!draft.screenImgPath) {
      notifyMessage('Scatta o scegli prima la foto dello schermo DISTO.');
      return;
    }
    void runOcrOnDataUrl(draft.screenImgPath, settings.distoModel);
  };

  const handleOpenCrosshairEditorForDraft = (isDa: boolean) => {
    const rawPath = isDa ? draft.refDaRawPath : draft.refARawPath;
    if (!rawPath) return;
    const initialParams = isDa ? draft.refDaParams : draft.refAParams;
    setCrosshairTarget({ isDa, rawPath, initialParams });
  };

  const handleConfirmCrosshair = async (params: CrosshairParams) => {
    if (!crosshairTarget) return;
    try {
      const burned = await renderBurnedCrosshairDataUrl(
        crosshairTarget.rawPath,
        params,
        0.88,
      );
      if (crosshairTarget.isDa) {
        setDraft((prev) => ({
          ...prev,
          refDaImgPath: burned,
          refDaRawPath: crosshairTarget.rawPath,
          refDaParams: params,
        }));
      } else {
        setDraft((prev) => ({
          ...prev,
          refAImgPath: burned,
          refARawPath: crosshairTarget.rawPath,
          refAParams: params,
        }));
      }
      setCrosshairTarget(null);
      notifyMessage('Foto con mirino collimato salvata!');
    } catch {
      setCrosshairTarget(null);
      notifyMessage('Errore nella generazione del mirino.');
    }
  };

  const handleRemoveDraftRefPhoto = (isDa: boolean) => {
    setDraft((prev) =>
      isDa
        ? {
            ...prev,
            refDaImgPath: null,
            refDaRawPath: null,
            refDaParams: { ...DEFAULT_CROSSHAIR_PARAMS },
          }
        : {
            ...prev,
            refAImgPath: null,
            refARawPath: null,
            refAParams: { ...DEFAULT_CROSSHAIR_PARAMS },
          },
    );
  };

  const getExistingMarkersForPlan = (
    planIdx: PlanIndex,
    excludePointId?: number,
    excludeStationIndex?: number,
  ) => {
    const stationMarkers = activeProject.stations
      .map((st, idx) => ({ st, idx }))
      .filter(
        (entry) =>
          entry.idx !== excludeStationIndex &&
          entry.st.planParams != null &&
          normalizePlanIndex(entry.st.planIndex) === planIdx,
      )
      .map((entry) => ({
        code: `ST${entry.idx + 1}`,
        label: entry.st.name.trim() || `STAZIONE ${entry.idx + 1}`,
        subLabel: formatStationGroundQuotaLabel(
          entry.st,
          surveyGeometry.stations[entry.idx]?.z,
        ),
        params: entry.st.planParams!,
        color: 'red' as const,
        kind: 'station' as const,
      }));

    const pointMarkers = points
      .map((pt, idx) => ({ pt, idx, code: `P${String(idx + 1).padStart(2, '0')}` }))
      .filter(
        (entry) =>
          entry.pt.planIndex === planIdx &&
          entry.pt.planParams !== null &&
          entry.pt.id !== excludePointId,
      )
      .map((entry) => {
        const relZ = surveyGeometry.points[entry.idx]?.relGroundElevation ?? 0;
        return {
          code: entry.code,
          label: entry.pt.toPoint.trim() || entry.code,
          subLabel: formatRelGroundQuotaLabel(relZ),
          params: entry.pt.planParams!,
          color: 'blue' as const,
          kind: 'point' as const,
        };
      });

    return [...stationMarkers, ...pointMarkers];
  };

  const handleOpenStationPlanMarker = (stationIndex: number) => {
    const station = activeProject.stations[stationIndex];
    if (!station) return;
    const plans = getProjectPlans(activeProject);
    const savedIdx = normalizePlanIndex(station.planIndex);
    const firstUploadedIdx = plans.findIndex(Boolean) + 1;
    const preferredIdx: PlanIndex = getPlanImageAt(plans, savedIdx)
      ? savedIdx
      : firstUploadedIdx > 0
        ? firstUploadedIdx
        : 1;
    const planImg = getPlanImageAt(plans, preferredIdx);
    if (!planImg) {
      notifyMessage('Carica prima una planimetria ad inizio lavoro.');
      return;
    }
    setPlanEditTarget({
      planIndex: preferredIdx,
      planImgPath: planImg,
      labelText: station.name.trim() || `STAZIONE ${stationIndex + 1}`,
      subLabel: formatStationGroundQuotaLabel(
        station,
        surveyGeometry.stations[stationIndex]?.z,
      ),
      initialParams: station.planParams ?? null,
      existingMarkers: getExistingMarkersForPlan(preferredIdx, undefined, stationIndex),
      stationIndex,
      markerColor: 'red',
      kind: 'station',
      availablePlans: plans,
    });
  };

  const handleOpenDraftPlanEditor = () => {
    const plans = getProjectPlans(activeProject);
    const planIdx = draft.planIndex;
    const planImg = getPlanImageAt(plans, planIdx);
    if (!planImg) {
      notifyMessage(`Carica prima Planimetria ${planIdx} in alto ad inizio lavoro.`);
      return;
    }
    const relZ = computePointRelGroundElevation(
      draft.vd,
      draft.prismHeight,
      draft.fromPoint,
      activeProject.stations,
      surveyGeometry.stations,
    );
    setPlanEditTarget({
      planIndex: planIdx,
      planImgPath: planImg,
      labelText: draft.toPoint.trim() || `P${String(points.length + 1).padStart(2, '0')}`,
      subLabel: formatRelGroundQuotaLabel(relZ),
      initialParams: draft.planParams,
      existingMarkers: getExistingMarkersForPlan(planIdx),
      markerColor: 'blue',
      kind: 'point',
      availablePlans: plans,
    });
  };

  const handleOpenSavedPointPlanEditor = (pt: SurveyPoint) => {
    const plans = getProjectPlans(activeProject);
    const planImg = getPlanImageAt(plans, pt.planIndex);
    if (!planImg) {
      notifyMessage(
        `Carica prima Planimetria ${pt.planIndex} in alto per posizionare il punto.`,
      );
      return;
    }
    const idx = points.findIndex((p) => p.id === pt.id);
    const fallbackCode = `P${String(Math.max(1, idx + 1)).padStart(2, '0')}`;
    const relZ =
      idx >= 0
        ? (surveyGeometry.points[idx]?.relGroundElevation ?? 0)
        : computePointRelGroundElevation(
            pt.vd,
            pt.prismHeight,
            pt.fromPoint,
            activeProject.stations,
            surveyGeometry.stations,
          );
    setPlanEditTarget({
      planIndex: pt.planIndex,
      planImgPath: planImg,
      labelText: pt.toPoint.trim() || fallbackCode,
      subLabel: formatRelGroundQuotaLabel(relZ),
      initialParams: pt.planParams,
      existingMarkers: getExistingMarkersForPlan(pt.planIndex, pt.id),
      existingPointId: pt.id,
      markerColor: 'blue',
      kind: 'point',
      availablePlans: plans,
    });
  };

  const handleSwitchModalPlan = (newPlanIndex: PlanIndex) => {
    if (!planEditTarget) return;
    const plans = getProjectPlans(activeProject);
    const newImg = getPlanImageAt(plans, newPlanIndex);
    if (!newImg) return;
    setPlanEditTarget({
      ...planEditTarget,
      planIndex: newPlanIndex,
      planImgPath: newImg,
      existingMarkers: getExistingMarkersForPlan(
        newPlanIndex,
        planEditTarget.existingPointId,
        planEditTarget.stationIndex,
      ),
    });
  };

  const handleConfirmPlanMarker = async (
    params: CrosshairParams,
    chosenPlanIndex: PlanIndex,
  ) => {
    if (!planEditTarget) return;
    if (planEditTarget.stationIndex !== undefined) {
      const idx = planEditTarget.stationIndex;
      handleStationChanged(idx, {
        planIndex: chosenPlanIndex,
        planParams: params,
      });
      notifyMessage(`Simbolo rosso stazione salvato su Planimetria ${chosenPlanIndex}.`);
    } else if (planEditTarget.existingPointId !== undefined) {
      const targetPt = points.find((p) => p.id === planEditTarget.existingPointId);
      if (targetPt) {
        await handleUpdatePoint({
          ...targetPt,
          planIndex: chosenPlanIndex,
          planParams: params,
        });
      }
    } else {
      setDraft((prev) => ({
        ...prev,
        planIndex: chosenPlanIndex,
        planParams: params,
      }));
      notifyMessage(`Simbolo blu punto salvato su Planimetria ${chosenPlanIndex}.`);
    }
    setPlanEditTarget(null);
  };

  const handleRemovePlanMarkerFromModal = async () => {
    if (!planEditTarget) return;
    if (planEditTarget.stationIndex !== undefined) {
      handleStationChanged(planEditTarget.stationIndex, { planParams: null });
      notifyMessage('Pin stazione rimosso dalla planimetria.');
    } else if (planEditTarget.existingPointId !== undefined) {
      const targetPt = points.find((p) => p.id === planEditTarget.existingPointId);
      if (targetPt) {
        await handleUpdatePoint({ ...targetPt, planParams: null });
      }
    } else {
      setDraft((prev) => ({ ...prev, planParams: null }));
    }
    setPlanEditTarget(null);
  };

  const handleAddPoint = async () => {
    if (activeProject.status === 'CLOSED') {
      notifyMessage('Progetto chiuso: riaprilo con Modifica prima di aggiungere punti.');
      return;
    }
    const haClean = draft.ha.trim();
    const hdClean = draft.hd.trim().replace(',', '.');
    const vdClean = draft.vd.trim().replace(',', '.');
    const measureClean = hdClean || draft.measure.trim().replace(',', '.');
    const fromClean = draft.fromPoint.trim();
    const toClean = draft.toPoint.trim();
    const prismClean = draft.prismHeight.trim().replace(',', '.');
    const notesClean = draft.notes.trim();
    const refDaNotesClean = draft.refDaNotes.trim();

    if (
      !haClean &&
      !hdClean &&
      !vdClean &&
      !measureClean &&
      !fromClean &&
      !toClean &&
      !prismClean &&
      !notesClean &&
      !refDaNotesClean &&
      !draft.screenImgPath &&
      !draft.refDaImgPath &&
      !draft.refAImgPath &&
      !draft.planParams
    ) {
      notifyMessage('Compila almeno un campo o una foto prima di aggiungere.');
      return;
    }

    const newPointData: Omit<SurveyPoint, 'id'> = {
      projectId: activeProject.id,
      timestampMillis: Date.now(),
      distoModel: settings.distoModel,
      measure: measureClean,
      ha: haClean,
      hd: hdClean,
      vd: vdClean,
      screenImgPath: draft.screenImgPath,
      fromPoint: fromClean,
      toPoint: toClean,
      prismHeight: prismClean,
      notes: notesClean,
      planIndex: draft.planIndex,
      planParams: draft.planParams,
      refDaNotes: refDaNotesClean,
      refDaImgPath: draft.refDaImgPath,
      refDaRawPath: draft.refDaRawPath,
      refDaParams: draft.refDaParams,
      refAImgPath: draft.refAImgPath,
      refARawPath: draft.refARawPath,
      refAParams: draft.refAParams,
    };

    const inserted = await insertSurveyPoint(newPointData);
    setAllPoints((prev) => [...prev, inserted]);
    fromPointManualRef.current = false;
    const defaultFrom = getDefaultFromPoint(activeProject.stations);
    setDraft((prev) => ({
      ...INITIAL_DRAFT_STATE,
      fromPoint: defaultFrom,
      planIndex: prev.planIndex,
      planParams: null,
      refDaParams: { ...DEFAULT_CROSSHAIR_PARAMS },
      refAParams: { ...DEFAULT_CROSSHAIR_PARAMS },
    }));

    updateActiveProject((p) => p);

    if (authUser) {
      void saveCloudSurveyPoint(authUser.uid, inserted).catch((err) => {
        console.error('Cloud save failed:', err);
      });
    }
    notifyMessage('Punto aggiunto alla tabella!');
  };

  const handleUpdatePoint = async (updated: SurveyPoint) => {
    const cleanHa = updated.ha.trim();
    const cleanHd = updated.hd.trim().replace(',', '.');
    const cleanVd = updated.vd.trim().replace(',', '.');
    const cleanMeasure = cleanHd || updated.measure.trim().replace(',', '.');
    const clean: SurveyPoint = {
      ...updated,
      ha: cleanHa,
      hd: cleanHd,
      vd: cleanVd,
      measure: cleanMeasure,
      prismHeight: updated.prismHeight.trim().replace(',', '.'),
      refDaNotes: updated.refDaNotes.trim(),
    };
    await updateSurveyPoint(clean);
    setAllPoints((prev) => prev.map((p) => (p.id === clean.id ? clean : p)));
    if (authUser) {
      void updateCloudSurveyPoint(authUser.uid, clean).catch((err) => {
        console.error('Cloud update failed:', err);
      });
    }
    notifyMessage('Punto aggiornato.');
  };

  const handleDeletePoint = async (target: SurveyPoint) => {
    await deleteSurveyPoint(target.id);
    setAllPoints((prev) => prev.filter((p) => p.id !== target.id));
    if (authUser) {
      void deleteCloudSurveyPoint(authUser.uid, target.id).catch((err) => {
        console.error('Cloud delete failed:', err);
      });
    }
    notifyMessage('Riga eliminata.');
  };

  const handleClearAll = async () => {
    const prevIds = points.map((p) => p.id);
    await clearProjectSurveyPoints(activeProject.id);
    setAllPoints((prev) => prev.filter((pt) => pt.projectId !== activeProject.id));
    if (authUser && prevIds.length > 0) {
      void clearCloudSurveyPoints(authUser.uid, prevIds).catch((err) => {
        console.error('Cloud clear failed:', err);
      });
    }
    notifyMessage('Tabella svuotata.');
  };

  const handleExport = async (format: ExportFormat) => {
    if (points.length === 0) {
      notifyMessage('La tabella è vuota: aggiungi almeno un punto.');
      return;
    }
    setIsExporting(true);
    try {
      const plans = getProjectPlans(activeProject);
      const fileName = await exportSurveyFile(points, activeProject.projectTitle, format, {
        surveyDateTime: activeProject.surveyDateTime,
        startCoordinates: activeProject.startCoordinates,
        stations: activeProject.stations,
        plan1ImgPath: plans[0] ?? null,
        plan2ImgPath: plans[1] ?? null,
        planImgPaths: plans,
      });
      const extraPlan =
        (format === 'CSV' || format === 'ZIP') && plans.some(Boolean)
          ? ' + planimetrie annotate'
          : '';
      notifyMessage(`File esportato: ${fileName}${extraPlan}`);
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'sconosciuto';
      notifyMessage(`Errore esportazione: ${msg}`);
    } finally {
      setIsExporting(false);
    }
  };

  useEffect(() => {
    if (!isSettingsOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setIsSettingsOpen(false);
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [isSettingsOpen]);

  const handleOpenSettings = () => {
    if (
      typeof window !== 'undefined' &&
      window.matchMedia('(min-width: 1024px)').matches
    ) {
      setIsSettingsOpen(true);
    } else {
      setSelectedTab(2);
    }
  };

  const hasLastToPoint = (points.at(-1)?.toPoint.trim().length ?? 0) > 0;
  const headerUser: HeaderUserProfile | null = authUser
    ? {
        email: authUser.email,
        displayName: authUser.displayName,
        photoURL: authUser.photoURL,
        uid: authUser.uid,
      }
    : null;

  return (
    <div className="min-h-screen bg-[#ECEAE6] text-[#1C1917] pt-safe dark:bg-[#141210] dark:text-[#F5F5F4]">
      <input
        ref={fileInputRef}
        type="file"
        accept="image/*"
        onChange={handleGalleryFileChange}
        className="hidden"
      />

      {/* Desktop / Expanded Two-Pane Layout (>= 1024px) */}
      <div className="mx-auto hidden max-w-[1440px] flex-col gap-3 p-4 lg:flex">
        <SurveyHeader
          projectTitle={activeProject.projectTitle}
          projectStatus={activeProject.status}
          savedProjectsCount={projects.length}
          surveyDateTime={activeProject.surveyDateTime}
          startCoordinates={activeProject.startCoordinates}
          stations={activeProject.stations}
          computedStationGrounds={computedStationGrounds}
          isLocating={isLocating}
          photoSource={photoSource}
          planImgPaths={activePlans}
          isDarkTheme={settings.isDarkTheme}
          user={headerUser}
          isAuthBusy={isAuthBusy}
          onProjectTitleChanged={setProjectTitle}
          onSurveyDateTimeChanged={setSurveyDateTime}
          onRefreshSurveyDateTime={refreshSurveyDateTime}
          onStartCoordinatesChanged={setStartCoordinates}
          onStationChanged={handleStationChanged}
          onAddStation={handleAddStation}
          onRemoveStation={handleRemoveStation}
          onOpenStationPlanMarker={handleOpenStationPlanMarker}
          onCaptureCoordinates={() => captureStartCoordinates(false)}
          onPhotoSourceChanged={setPhotoSource}
          onCapturePlan={handleCapturePlan}
          onRemovePlan={handleRemovePlan}
          onAddPlan={handleAddPlan}
          onRemovePlanSlot={handleRemovePlanSlot}
          onPreviewPhoto={(path, title) => setPreviewPhoto({ path, title })}
          onUnlockProject={() => handleSelectProject(activeProject.id, true)}
          onOpenProjectsManager={() => setIsProjectsModalOpen(true)}
          onToggleTheme={toggleDarkTheme}
          onSignIn={handleSignIn}
          onSignOut={handleSignOut}
          onOpenSettings={handleOpenSettings}
        />

        <div className="grid grid-cols-12 items-start gap-4">
          <div className="col-span-5 xl:col-span-6">
            <CapturePane
              draft={draft}
              stations={activeProject.stations}
              computedStations={surveyGeometry.stations}
              projectStatus={activeProject.status}
              photoSource={photoSource}
              planImgPaths={activePlans}
              hasLastToPoint={hasLastToPoint}
              isOcrRunning={isOcrRunning}
              listeningField={listeningField}
              onOpenCameraForScreen={() => setActiveCameraMode('SCREEN_OCR')}
              onPickScreenFromGallery={() => launchGallery('SCREEN')}
              onRerunOcr={handleRerunOcr}
              onRemoveScreenPhoto={() =>
                setDraft((prev) => ({ ...prev, screenImgPath: null }))
              }
              onHaChanged={(ha) => setDraft((p) => ({ ...p, ha }))}
              onHdChanged={(hd) => setDraft((p) => ({ ...p, hd, measure: hd }))}
              onVdChanged={(vd) => setDraft((p) => ({ ...p, vd }))}
              onFromPointChanged={(fromPoint) => {
                fromPointManualRef.current = true;
                setDraft((p) => ({ ...p, fromPoint }));
              }}
              onToPointChanged={(toPoint) => setDraft((p) => ({ ...p, toPoint }))}
              onPrismHeightChanged={(prismHeight) =>
                setDraft((p) => ({ ...p, prismHeight }))
              }
              onNotesChanged={(notes) => setDraft((p) => ({ ...p, notes }))}
              onPlanIndexChanged={(planIndex) =>
                setDraft((p) => ({
                  ...p,
                  planIndex,
                  planParams: p.planIndex === planIndex ? p.planParams : null,
                }))
              }
              onOpenPlanMarkerEditor={handleOpenDraftPlanEditor}
              onClearDraftPlanMarker={() =>
                setDraft((p) => ({ ...p, planParams: null }))
              }
              onCopyLastToPoint={handleCopyLastToPoint}
              onToggleVoice={handleToggleVoice}
              onOpenCameraForRef={(isDa) =>
                setActiveCameraMode(
                  isDa ? 'REF_DA_CROSSHAIR' : 'REF_A_CROSSHAIR',
                )
              }
              onPickRefFromGallery={(isDa) =>
                launchGallery(isDa ? 'REF_DA' : 'REF_A')
              }
              onEditRefCrosshair={handleOpenCrosshairEditorForDraft}
              onRemoveRefPhoto={handleRemoveDraftRefPhoto}
              onPreviewPhoto={(path, title) => setPreviewPhoto({ path, title })}
              onAddPoint={handleAddPoint}
            />
          </div>

          <div className="col-span-7 xl:col-span-6">
            <TableAndExportPane
              points={points}
              stations={activeProject.stations}
              projectStatus={activeProject.status}
              planImgPaths={activePlans}
              isExporting={isExporting}
              onExport={handleExport}
              onUpdatePoint={handleUpdatePoint}
              onEditPointPlanMarker={handleOpenSavedPointPlanEditor}
              onDeletePoint={handleDeletePoint}
              onClearAll={handleClearAll}
              onPreviewPhoto={(path, title) => setPreviewPhoto({ path, title })}
            />
          </div>
        </div>

        <ProjectsBottomBar
          projectTitle={activeProject.projectTitle}
          projectStatus={activeProject.status}
          savedProjectsCount={projects.length}
          onFinishProject={handleFinishProject}
          onNewProject={handleCreateNewProject}
          onEditOrOpenProjects={() => setIsProjectsModalOpen(true)}
          onDeleteCurrentProject={() => void handleDeleteProjectById(activeProject.id)}
        />
      </div>

      {/* Compact / Handheld Native Mobile Layout (< 1024px) */}
      <div className="flex flex-col gap-3 p-3 pt-safe pb-28 lg:hidden">
        <SurveyHeader
          projectTitle={activeProject.projectTitle}
          projectStatus={activeProject.status}
          savedProjectsCount={projects.length}
          surveyDateTime={activeProject.surveyDateTime}
          startCoordinates={activeProject.startCoordinates}
          stations={activeProject.stations}
          computedStationGrounds={computedStationGrounds}
          isLocating={isLocating}
          photoSource={photoSource}
          planImgPaths={activePlans}
          isDarkTheme={settings.isDarkTheme}
          user={headerUser}
          isAuthBusy={isAuthBusy}
          onProjectTitleChanged={setProjectTitle}
          onSurveyDateTimeChanged={setSurveyDateTime}
          onRefreshSurveyDateTime={refreshSurveyDateTime}
          onStartCoordinatesChanged={setStartCoordinates}
          onStationChanged={handleStationChanged}
          onAddStation={handleAddStation}
          onRemoveStation={handleRemoveStation}
          onOpenStationPlanMarker={handleOpenStationPlanMarker}
          onCaptureCoordinates={() => captureStartCoordinates(false)}
          onPhotoSourceChanged={setPhotoSource}
          onCapturePlan={handleCapturePlan}
          onRemovePlan={handleRemovePlan}
          onAddPlan={handleAddPlan}
          onRemovePlanSlot={handleRemovePlanSlot}
          onPreviewPhoto={(path, title) => setPreviewPhoto({ path, title })}
          onUnlockProject={() => handleSelectProject(activeProject.id, true)}
          onOpenProjectsManager={() => setIsProjectsModalOpen(true)}
          onToggleTheme={toggleDarkTheme}
          onSignIn={handleSignIn}
          onSignOut={handleSignOut}
          onOpenSettings={handleOpenSettings}
        />

        {/* Tab Content View */}
        <main className="space-y-4">
          {selectedTab === 0 ? (
            <div className="space-y-4">
              <div className="rounded-2xl border border-[#A8A29E]/30 bg-[#FAF9F6] p-3 shadow-xs dark:border-[#57534E]/40 dark:bg-[#1E1B18]">
                <div className="flex items-center justify-between gap-2">
                  <div className="min-w-0 flex-1">
                    <p className="text-[11px] font-semibold text-[#57534E] dark:text-[#A8A29E]">
                      Stazione attiva
                    </p>
                    <p className="truncate text-xs font-bold text-[#1C1917] dark:text-[#F5F5F4]">
                      {activeProject.stations[0]?.name.trim() || 'STAZIONE 1'} (Altezza: {activeProject.stations[0]?.height || '1.540'} m)
                    </p>
                  </div>
                  <button
                    type="button"
                    onClick={() => setIsProjectsModalOpen(true)}
                    className="rounded-lg bg-[#EA580C]/10 px-2.5 py-1 text-xs font-bold text-[#EA580C] dark:bg-[#FB923C]/15 dark:text-[#FB923C]"
                  >
                    Modifica dati
                  </button>
                </div>
              </div>

              <CapturePane
                draft={draft}
                stations={activeProject.stations}
                computedStations={surveyGeometry.stations}
                projectStatus={activeProject.status}
                photoSource={photoSource}
                planImgPaths={activePlans}
                hasLastToPoint={hasLastToPoint}
                isOcrRunning={isOcrRunning}
                listeningField={listeningField}
                onOpenCameraForScreen={() => setActiveCameraMode('SCREEN_OCR')}
                onPickScreenFromGallery={() => launchGallery('SCREEN')}
                onRerunOcr={handleRerunOcr}
                onRemoveScreenPhoto={() =>
                  setDraft((prev) => ({ ...prev, screenImgPath: null }))
                }
                onHaChanged={(ha) => setDraft((p) => ({ ...p, ha }))}
                onHdChanged={(hd) => setDraft((p) => ({ ...p, hd, measure: hd }))}
                onVdChanged={(vd) => setDraft((p) => ({ ...p, vd }))}
                onFromPointChanged={(fromPoint) => {
                  fromPointManualRef.current = true;
                  setDraft((p) => ({ ...p, fromPoint }));
                }}
                onToPointChanged={(toPoint) => setDraft((p) => ({ ...p, toPoint }))}
                onPrismHeightChanged={(prismHeight) =>
                  setDraft((p) => ({ ...p, prismHeight }))
                }
                onNotesChanged={(notes) => setDraft((p) => ({ ...p, notes }))}
                onPlanIndexChanged={(planIndex) =>
                  setDraft((p) => ({
                    ...p,
                    planIndex,
                    planParams: p.planIndex === planIndex ? p.planParams : null,
                  }))
                }
                onOpenPlanMarkerEditor={handleOpenDraftPlanEditor}
                onClearDraftPlanMarker={() =>
                  setDraft((p) => ({ ...p, planParams: null }))
                }
                onCopyLastToPoint={handleCopyLastToPoint}
                onToggleVoice={handleToggleVoice}
                onOpenCameraForRef={(isDa) =>
                  setActiveCameraMode(isDa ? 'REF_DA_CROSSHAIR' : 'REF_A_CROSSHAIR')
                }
                onPickRefFromGallery={(isDa) =>
                  launchGallery(isDa ? 'REF_DA' : 'REF_A')
                }
                onEditRefCrosshair={handleOpenCrosshairEditorForDraft}
                onRemoveRefPhoto={handleRemoveDraftRefPhoto}
                onPreviewPhoto={(path, title) => setPreviewPhoto({ path, title })}
                onAddPoint={handleAddPoint}
              />
            </div>
          ) : selectedTab === 1 ? (
            <div className="space-y-4">
              <TableAndExportPane
                points={points}
                stations={activeProject.stations}
                projectStatus={activeProject.status}
                planImgPaths={activePlans}
                isExporting={isExporting}
                onExport={handleExport}
                onUpdatePoint={handleUpdatePoint}
                onEditPointPlanMarker={handleOpenSavedPointPlanEditor}
                onDeletePoint={handleDeletePoint}
                onClearAll={handleClearAll}
                onPreviewPhoto={(path, title) => setPreviewPhoto({ path, title })}
              />

              <ProjectsBottomBar
                projectTitle={activeProject.projectTitle}
                projectStatus={activeProject.status}
                savedProjectsCount={projects.length}
                onFinishProject={handleFinishProject}
                onNewProject={handleCreateNewProject}
                onEditOrOpenProjects={() => setIsProjectsModalOpen(true)}
                onDeleteCurrentProject={() => void handleDeleteProjectById(activeProject.id)}
              />
            </div>
          ) : (
            <AccountSettingsView
              user={headerUser}
              isAuthBusy={isAuthBusy}
              isDarkTheme={settings.isDarkTheme}
              distoModel={settings.distoModel}
              photoSource={photoSource}
              pointsCount={points.length}
              onSignIn={handleSignIn}
              onSignOut={handleSignOut}
              onToggleTheme={toggleDarkTheme}
              onDistoModelChanged={setDistoModel}
              onPhotoSourceChanged={setPhotoSource}
            />
          )}
        </main>
      </div>

      {/* Mobile Bottom Navigation Bar */}
      <nav
        aria-label="Navigazione principale"
        className="fixed inset-x-0 bottom-0 z-30 flex h-16 items-center border-t border-[#A8A29E]/30 bg-[#FAF9F6]/95 px-2 pb-safe backdrop-blur-md lg:hidden dark:border-[#57534E]/50 dark:bg-[#1E1B18]/95"
      >
        <button
          type="button"
          onClick={() => setSelectedTab(0)}
          className={`flex flex-1 flex-col items-center justify-center gap-0.5 text-xs font-bold transition-colors ${
            selectedTab === 0
              ? 'text-[#EA580C] dark:text-[#FB923C]'
              : 'text-[#57534E] dark:text-[#A8A29E]'
          }`}
        >
          <Camera className="h-5 w-5" />
          <span>Acquisizione</span>
        </button>

        <button
          type="button"
          onClick={() => setSelectedTab(1)}
          className={`relative flex flex-1 flex-col items-center justify-center gap-0.5 text-xs font-bold transition-colors ${
            selectedTab === 1
              ? 'text-[#EA580C] dark:text-[#FB923C]'
              : 'text-[#57534E] dark:text-[#A8A29E]'
          }`}
        >
          <div className="relative">
            <Table2 className="h-5 w-5" />
            {points.length > 0 && (
              <span className="absolute -top-1.5 -right-3 flex min-w-[18px] items-center justify-center rounded-full bg-[#EA580C] px-1 font-mono text-[10px] font-bold tabular-nums text-white dark:bg-[#FB923C] dark:text-[#2B1204]">
                {points.length}
              </span>
            )}
          </div>
          <span>Tabella</span>
        </button>

        <button
          type="button"
          onClick={() => setSelectedTab(2)}
          className={`flex flex-1 flex-col items-center justify-center gap-0.5 text-xs font-bold transition-colors ${
            selectedTab === 2
              ? 'text-[#EA580C] dark:text-[#FB923C]'
              : 'text-[#57534E] dark:text-[#A8A29E]'
          }`}
        >
          <Settings className="h-5 w-5" />
          <span>Impostazioni</span>
        </button>
      </nav>

      {/* Fullscreen Overlays */}
      {crosshairTarget && (
        <CrosshairEditorModal
          target={crosshairTarget}
          onConfirm={handleConfirmCrosshair}
          onCancel={() => setCrosshairTarget(null)}
        />
      )}

      {planEditTarget && (
        <PlanPointModal
          target={planEditTarget}
          onConfirm={(params, chosenPlan) =>
            void handleConfirmPlanMarker(params, chosenPlan)
          }
          onSwitchPlan={handleSwitchModalPlan}
          onRemoveMarker={() => void handleRemovePlanMarkerFromModal()}
          onCancel={() => setPlanEditTarget(null)}
        />
      )}

      {activeCameraMode && (
        <CameraCaptureModal
          mode={activeCameraMode}
          onCaptured={(dataUrl, liveParams) => {
            const mode = activeCameraMode;
            setActiveCameraMode(null);
            if (mode === 'SCREEN_OCR') {
              void handleScreenPhotoReady(dataUrl);
            } else if (mode === 'REF_DA_CROSSHAIR') {
              handleReferencePhotoReady(true, dataUrl, liveParams);
            } else if (mode === 'REF_A_CROSSHAIR') {
              handleReferencePhotoReady(false, dataUrl, liveParams);
            } else if (mode.startsWith('PLAN_')) {
              const num = Number(mode.slice(5)) || 1;
              handlePlanPhotoReady(num, dataUrl);
            }
          }}
          onPickFromGallery={() => {
            const mode = activeCameraMode;
            setActiveCameraMode(null);
            if (mode === 'SCREEN_OCR') launchGallery('SCREEN');
            else if (mode === 'REF_DA_CROSSHAIR') launchGallery('REF_DA');
            else if (mode === 'REF_A_CROSSHAIR') launchGallery('REF_A');
            else if (mode.startsWith('PLAN_')) launchGallery(mode as GalleryTarget);
          }}
          onClose={() => setActiveCameraMode(null)}
        />
      )}

      {previewPhoto && (
        <PhotoPreviewModal
          imagePath={previewPhoto.path}
          title={previewPhoto.title}
          onDismiss={() => setPreviewPhoto(null)}
        />
      )}

      {isProjectsModalOpen && (
        <ProjectsManagerModal
          projects={projects}
          activeProjectId={activeProject.id}
          pointCountsByProject={pointCountsByProject}
          onSelectProject={handleSelectProject}
          onCreateNewProject={handleCreateNewProject}
          onDeleteProject={(id) => void handleDeleteProjectById(id)}
          onClose={() => setIsProjectsModalOpen(false)}
        />
      )}

      {isSettingsOpen && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label="Impostazioni account e versione app"
          onClick={() => setIsSettingsOpen(false)}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/55 p-4 backdrop-blur-xs"
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className="max-h-[90vh] w-full max-w-lg overflow-y-auto rounded-[18px]"
          >
            <AccountSettingsView
              user={headerUser}
              isAuthBusy={isAuthBusy}
              isDarkTheme={settings.isDarkTheme}
              distoModel={settings.distoModel}
              photoSource={photoSource}
              pointsCount={points.length}
              isModal
              onSignIn={handleSignIn}
              onSignOut={handleSignOut}
              onToggleTheme={toggleDarkTheme}
              onDistoModelChanged={setDistoModel}
              onPhotoSourceChanged={setPhotoSource}
              onClose={() => setIsSettingsOpen(false)}
            />
          </div>
        </div>
      )}

      {/* Toast / Snackbar */}
      {toastMessage && (
        <div
          role="status"
          aria-live="polite"
          className="fixed bottom-20 left-1/2 z-50 -translate-x-1/2 rounded-xl bg-[#1C1917] px-4 py-2.5 text-sm font-medium text-white shadow-lg lg:bottom-6 dark:bg-[#F5F5F4] dark:text-[#1C1917]"
        >
          {toastMessage}
        </div>
      )}
    </div>
  );
}

export default App;
